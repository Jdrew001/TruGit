#ifndef TRUGIT_MAIN_THREAD_SAMPLE_H
#define TRUGIT_MAIN_THREAD_SAMPLE_H
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <ptrauth.h>
#include <uuid/uuid.h>

// Capture the bounds once, on the app's main thread. Never suspend that thread:
// the watchdog may need a lock held by the very code it is diagnosing.
typedef struct {
    thread_t thread;
    uintptr_t lower, upper;
} TGMainStack;

static inline TGMainStack TGCurrentStack(void) {
    pthread_t main = pthread_self();
    uintptr_t top = (uintptr_t)pthread_get_stackaddr_np(main);
    return (TGMainStack){pthread_mach_thread_np(main), top - pthread_get_stacksize_np(main), top};
}

// A best-effort frame-pointer walk. A recovering thread can change its stack
// between reads, so only accept complete, aligned, monotonically advancing frames.
static inline int TGSampleMain(TGMainStack stack, uintptr_t *addresses, int capacity, int64_t *cpuMicros) {
    thread_basic_info_data_t info = {0};
    mach_msg_type_number_t size = THREAD_BASIC_INFO_COUNT;
    if (thread_info(stack.thread, THREAD_BASIC_INFO, (thread_info_t)&info, &size) == KERN_SUCCESS) {
        *cpuMicros = ((int64_t)info.user_time.seconds + info.system_time.seconds) * 1000000
            + info.user_time.microseconds + info.system_time.microseconds;
    }
    if (capacity < 2) return 0;
    int count = 0;
#if defined(__arm64__)
    arm_thread_state64_t state;
    size = ARM_THREAD_STATE64_COUNT;
    if (thread_get_state(stack.thread, ARM_THREAD_STATE64, (thread_state_t)&state, &size) != KERN_SUCCESS) return 0;
    addresses[count++] = arm_thread_state64_get_pc(state);
    addresses[count++] = arm_thread_state64_get_lr(state);
    uintptr_t frame = arm_thread_state64_get_fp(state);
#elif defined(__x86_64__)
    x86_thread_state64_t state;
    size = x86_THREAD_STATE64_COUNT;
    if (thread_get_state(stack.thread, x86_THREAD_STATE64, (thread_state_t)&state, &size) != KERN_SUCCESS) return 0;
    addresses[count++] = state.__rip;
    uintptr_t frame = state.__rbp;
#endif
    struct { uintptr_t next, address; } record;
    while (count < capacity && frame >= stack.lower && frame <= stack.upper - sizeof(record)
           && frame % sizeof(uintptr_t) == 0) {
        mach_vm_size_t bytes = 0;
        if (mach_vm_read_overwrite(mach_task_self(), frame, sizeof(record), (mach_vm_address_t)&record, &bytes)
            != KERN_SUCCESS || bytes != sizeof(record)) break;
        uintptr_t address = (uintptr_t)ptrauth_strip((void *)record.address, ptrauth_key_return_address);
        if (address && address != addresses[count - 1]) addresses[count++] = address;
        if (record.next <= frame) break;
        frame = record.next;
    }
    return count;
}

// Only called with image bases supplied by dladdr in this process.
static inline bool TGImageUUID(const void *base, unsigned char *result) {
    const struct mach_header_64 *header = base;
    if (header->magic != MH_MAGIC_64) return false;
    const struct load_command *command = (const struct load_command *)(header + 1);
    for (uint32_t index = 0; index < header->ncmds; ++index) {
        if (command->cmd == LC_UUID) {
            uuid_copy(result, ((const struct uuid_command *)command)->uuid);
            return true;
        }
        command = (const struct load_command *)((const char *)command + command->cmdsize);
    }
    return false;
}
#endif
