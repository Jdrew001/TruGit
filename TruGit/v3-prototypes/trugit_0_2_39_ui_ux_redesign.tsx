import React, { useState, useMemo, useEffect } from 'react';
import {
  GitBranch,
  GitCommit,
  GitMerge,
  GitPullRequest,
  Tag,
  Archive,
  ArrowUp,
  ArrowDown,
  Undo2,
  Redo2,
  Terminal,
  Search,
  Sparkles,
  Folder,
  FolderOpen,
  ChevronRight,
  ChevronDown,
  Check,
  Copy,
  Pin,
  Plus,
  X,
  FileCode,
  FileText,
  FileJson,
  Layers,
  ListTree,
  ListFilter,
  Settings,
  Command,
  MoreHorizontal,
  Edit3,
  CheckCircle2,
  Laptop,
  Globe,
  PanelLeft,
  RefreshCw,
  Eye,
  ChevronLeft,
  Link2,
  ExternalLink,
  XCircle,
  MessageSquare,
  FileDiff,
  ArrowRight,
  Bot,
  WrapText,
  Columns2,
  Rows3,
  Send,
  ShieldAlert,
  FolderSearch
} from 'lucide-react';

// ============================================================================
// COMMIT FILE DIFF & MERGE COMMIT DATA MODEL (FROM SCREENSHOT image_474467.png)
// ============================================================================

const CALM_NAV_MODEL = {
  pinned: [
    { id: 'pin-release', label: 'release', status: 'HEAD', active: true, targetSha: '83289c2' },
    { id: 'pin-development', label: 'development', behind: 2, targetSha: 'c4f19a8' },
    { id: 'pin-main', label: 'main', behind: 12, targetSha: 'c4f19a8' },
  ],
  localCount: 83,
  localBranches: [
    { id: 'loc-release', label: 'release', status: 'HEAD', active: true, targetSha: '83289c2' },
    { id: 'loc-development', label: 'development', behind: 2, targetSha: 'c4f19a8' },
    { id: 'loc-staging', label: 'staging', targetSha: '9e08958' },
    { id: 'loc-escape', label: 'feature/email-studio-picker-escape', targetSha: '83289c2' },
    { id: 'loc-mobile-qa', label: 'feature/mobile-production-qa-process', targetSha: '83289c2' },
    { id: 'loc-fix-select', label: 'fix/custom-select-escape', targetSha: '7b41d02' },
  ],
  remoteCount: 87,
  remoteTopBranches: [
    { id: 'rem-release', label: 'origin/release', active: true, targetSha: '83289c2' },
    { id: 'rem-dev', label: 'origin/development', targetSha: 'c4f19a8' },
    { id: 'rem-staging', label: 'origin/staging', targetSha: '9e08958' },
  ],
  remoteFolders: [
    {
      id: 'folder-feature',
      prefix: 'feature/',
      count: 24,
      items: [
        'feature/email-studio-picker-escape',
        'feature/mobile-production-qa-process',
        'feature/unified-care-backlog-final',
        'feature/notification-delivery-contract-187',
      ],
    },
    {
      id: 'folder-fix',
      prefix: 'fix/',
      count: 18,
      items: [
        'fix/custom-select-escape',
        'fix/toast-dedupe',
        'fix/dropdown-keyboard-focus',
      ],
    },
    {
      id: 'folder-codex',
      prefix: 'codex/',
      count: 9,
      items: [
        'codex/automate-issue-triage',
        'codex/metrics-center',
      ],
    },
    {
      id: 'folder-copilot',
      prefix: 'copilot/',
      count: 12,
      items: [
        'copilot/frontend-service-specs',
        'copilot/core-services-coverage',
      ],
    },
    {
      id: 'folder-devin',
      prefix: 'devin/',
      count: 6,
      items: [
        'devin/1780198311-staff-chat-module',
      ],
    },
  ],
  worktreesCount: 16,
  worktrees: [
    { name: 'angular-structure-app', branch: 'release', path: '/Users/drewatkison/Documents/angular-structure-app', active: true },
    { name: 'wt-picker-escape', branch: 'feature/email-studio-picker-escape', path: '/Users/drewatkison/Documents/wt-picker-escape' },
    { name: 'kingdom-flow-workspace', branch: 'feature/mobile-production-qa-process', path: '/Users/drewatkison/Documents/kingdom-flow-workspace' },
  ],
  stashesCount: 10,
  stashes: [
    { id: 'stash@{0}', label: 'WIP: dropdown keyboard focus ring' },
    { id: 'stash@{1}', label: 'WIP: studio toolbar spacing' },
    { id: 'stash@{2}', label: 'WIP: custom-select aria attributes' },
  ],
  tagsCount: 165,
  tags: [
    { name: 'v2.18.4', commit: '37108c6' },
    { name: 'v2.18.3', commit: '80b87fd' },
    { name: 'v2.18.2', commit: 'c4f19a8' },
  ],
};

const PR_WORKSPACE_TABS = [
  { id: 'kingdom-flow', name: 'Kingdom Flow', badge: '2', color: 'sky', isWorkspaceChip: true, group: 'Kingdom Flow' },
  { id: 'app', name: 'app', badge: null, color: 'emerald', worktree: false, group: 'Kingdom Flow' },
  { id: 'api', name: 'api', badge: null, color: 'sky', worktree: false, group: 'Kingdom Flow' },
  { id: 'faith-tab', name: 'Faith Tab', badge: '2', color: 'purple', worktree: false, group: 'Kingdom Flow' },
  { id: 'kingdom-ws', name: 'kingdom-flow-workspace', badge: null, color: 'amber', worktree: true, group: 'Kingdom Flow' },
  { id: 'liquid-body', name: 'liquid-body-health', badge: null, color: 'emerald', worktree: false, group: 'Client & Health' },
  { id: 'patient-portal', name: 'patient-intake-web', badge: null, color: 'emerald', worktree: false, group: 'Client & Health' },
  { id: 'trugit', name: 'TruGit', badge: null, color: 'amber', worktree: false, group: 'Tools & Mods' },
  { id: 'frontier', name: 'frontier-life-rdr2', badge: null, color: 'slate', worktree: false, group: 'Tools & Mods' },
  { id: 'vitals', name: 'vitals-mod', badge: null, color: 'rose', worktree: false, group: 'Tools & Mods' },
  { id: 'design-tokens', name: 'sequoia-ui-kit', badge: '1', color: 'indigo', worktree: false, group: 'Design Systems' },
  { id: 'icon-pack', name: 'sf-symbols-bridge', badge: null, color: 'sky', worktree: false, group: 'Design Systems' },
  { id: 'infra-iac', name: 'terraform-aws-core', badge: null, color: 'amber', worktree: false, group: 'Cloud & Infra' },
  { id: 'edge-workers', name: 'cf-edge-router', badge: null, color: 'sky', worktree: false, group: 'Cloud & Infra' },
  { id: 'mobile-sdk', name: 'swift-networking-sdk', badge: '3', color: 'purple', worktree: false, group: 'Mobile iOS' },
  { id: 'legacy-v1', name: 'archive-monolith-v1', badge: null, color: 'slate', worktree: false, group: 'Archive' },
];

const REPO_GROUPS = [
  { id: 'Kingdom Flow', label: 'Kingdom Flow', dot: 'bg-sky-400', pinned: true },
  { id: 'Client & Health', label: 'Client & Health', dot: 'bg-emerald-400', pinned: true },
  { id: 'Tools & Mods', label: 'Tools & Mods', dot: 'bg-amber-400', pinned: true },
  { id: 'Design Systems', label: 'Design Systems', dot: 'bg-indigo-400', pinned: false },
  { id: 'Cloud & Infra', label: 'Cloud & Infra', dot: 'bg-cyan-400', pinned: false },
  { id: 'Mobile iOS', label: 'Mobile iOS', dot: 'bg-purple-400', pinned: false },
  { id: 'Archive', label: 'Archive', dot: 'bg-white/35', pinned: false },
];

const PR_FILES_34 = [
  {
    id: 'f1',
    folder: 'src/app',
    name: 'app-routing.module.ts',
    path: 'src/app/app-routing.module.ts',
    status: 'Modified',
    additions: 5,
    deletions: 0,
    hunkHeader: 'New lines 64–74   const routes: Routes = [',
    lines: [
      { oldNum: 64, newNum: 64, type: 'context', code: "    loadChildren: () => import('./messages/messages.module').then(m => m.MessagesPageModule)," },
      { oldNum: 65, newNum: 65, type: 'context', code: '    canActivate: [InitialLoadGuard, AuthGuard]' },
      { oldNum: 66, newNum: 66, type: 'context', code: '  },' },
      { oldNum: null, newNum: 67, type: 'add', code: '  {' },
      { oldNum: null, newNum: 68, type: 'add', code: "    path: 'staff-chat'," },
      { oldNum: null, newNum: 69, type: 'add', code: "    loadChildren: () => import('./staff-chat/staff-chat.module').then(m => m.StaffChatModule)," },
      { oldNum: null, newNum: 70, type: 'add', code: '    canActivate: [InitialLoadGuard, AuthGuard]' },
      { oldNum: null, newNum: 71, type: 'add', code: '  },' },
      { oldNum: 67, newNum: 72, type: 'context', code: '  {' },
      { oldNum: 68, newNum: 73, type: 'context', code: "    path: 'settings'," },
      { oldNum: 69, newNum: 74, type: 'context', code: "    loadChildren: () => import('./settings/settings.module').then(m => m.SettingsPageModule)," },
    ]
  },
  { id: 'f2', folder: 'src/app/services', name: 'staff-presence.service.ts', path: 'src/app/services/staff-presence.service.ts', status: 'Added', additions: 64, deletions: 0 },
  { id: 'f3', folder: 'src/app/staff-chat', name: 'staff-chat.module.ts', path: 'src/app/staff-chat/staff-chat.module.ts', status: 'Added', additions: 38, deletions: 0 },
  { id: 'f4', folder: 'src/app/staff-chat', name: 'staff-chat-routing.module.ts', path: 'src/app/staff-chat/staff-chat-routing.module.ts', status: 'Added', additions: 22, deletions: 0 },
  { id: 'f5', folder: 'src/app/staff-chat', name: 'staff-chat.page.ts', path: 'src/app/staff-chat/staff-chat.page.ts', status: 'Added', additions: 112, deletions: 0 },
  { id: 'f6', folder: 'src/app/staff-chat', name: 'staff-chat.page.html', path: 'src/app/staff-chat/staff-chat.page.html', status: 'Added', additions: 84, deletions: 0 },
  { id: 'f7', folder: 'src/app/staff-chat', name: 'staff-chat.page.scss', path: 'src/app/staff-chat/staff-chat.page.scss', status: 'Added', additions: 49, deletions: 0 },
  { id: 'f8', folder: 'src/app/staff-chat/components/chat-conversation', name: 'chat-conversation.component.ts', path: 'src/app/staff-chat/components/chat-conversation/chat-conversation.component.ts', status: 'Added', additions: 96, deletions: 0 },
  { id: 'f9', folder: 'src/app/staff-chat/components/chat-conversation', name: 'chat-conversation.component.html', path: 'src/app/staff-chat/components/chat-conversation/chat-conversation.component.html', status: 'Added', additions: 73, deletions: 0 },
  { id: 'f10', folder: 'src/app/staff-chat/components/chat-conversation', name: 'chat-conversation.component.scss', path: 'src/app/staff-chat/components/chat-conversation/chat-conversation.component.scss', status: 'Added', additions: 41, deletions: 0 },
  { id: 'f11', folder: 'src/app/staff-chat/components/chat-list', name: 'chat-list.component.ts', path: 'src/app/staff-chat/components/chat-list/chat-list.component.ts', status: 'Added', additions: 78, deletions: 0 },
  { id: 'f12', folder: 'src/app/staff-chat/components/chat-list', name: 'chat-list.component.html', path: 'src/app/staff-chat/components/chat-list/chat-list.component.html', status: 'Added', additions: 65, deletions: 0 },
  { id: 'f13', folder: 'src/app/staff-chat/components/chat-list', name: 'chat-list.component.scss', path: 'src/app/staff-chat/components/chat-list/chat-list.component.scss', status: 'Added', additions: 34, deletions: 0 },
  { id: 'f14', folder: 'src/app/staff-chat/components/new-chat-modal', name: 'new-chat-modal.component.ts', path: 'src/app/staff-chat/components/new-chat-modal/new-chat-modal.component.ts', status: 'Added', additions: 88, deletions: 0 },
  { id: 'f15', folder: 'src/app/staff-chat/components/new-chat-modal', name: 'new-chat-modal.component.html', path: 'src/app/staff-chat/components/new-chat-modal/new-chat-modal.component.html', status: 'Added', additions: 54, deletions: 0 },
  { id: 'f16', folder: 'src/app/staff-chat/components/new-chat-modal', name: 'new-chat-modal.component.scss', path: 'src/app/staff-chat/components/new-chat-modal/new-chat-modal.component.scss', status: 'Added', additions: 24, deletions: 0 },
  { id: 'f17', folder: 'src/app/staff-chat/models', name: 'chat-message.model.ts', path: 'src/app/staff-chat/models/chat-message.model.ts', status: 'Added', additions: 19, deletions: 0 },
  { id: 'f18', folder: 'src/app/staff-chat/models', name: 'chat-thread.model.ts', path: 'src/app/staff-chat/models/chat-thread.model.ts', status: 'Added', additions: 21, deletions: 0 },
  { id: 'f19', folder: 'src/app/staff-chat/models', name: 'index.ts', path: 'src/app/staff-chat/models/index.ts', status: 'Added', additions: 3, deletions: 0 },
  { id: 'f20', folder: 'src/app/staff-chat/services', name: 'chat-socket.service.ts', path: 'src/app/staff-chat/services/chat-socket.service.ts', status: 'Added', additions: 68, deletions: 0 },
  { id: 'f21', folder: 'src/app/staff-chat/services', name: 'chat-state.service.ts', path: 'src/app/staff-chat/services/chat-state.service.ts', status: 'Added', additions: 59, deletions: 0 },
];

const PULL_REQUESTS = [
  {
    number: 34,
    state: 'open',
    title: 'feat: Add internal staff-to-staff chat module',
    author: 'Devin',
    authorType: 'bot',
    updatedAt: 'Aug 11, 2026',
    openedAt: 'May 30, 2026',
    sourceBranch: 'Jdrew001:devin/1780198311-staff-chat-module',
    targetBranch: 'Jdrew001:development',
    draft: false,
    reviewRequested: false,
    statusNote: 'No review from me',
    unread: true,
    summary:
      'Introduces a lazy-loaded StaffChatModule under /staff-chat guarded by InitialLoadGuard and AuthGuard, complete with real-time WebSocket message streaming, thread search, and a new-conversation modal.',
    files: PR_FILES_34,
    initialComments: [
      {
        id: 'c1',
        author: 'Devin',
        role: 'AI Engineer',
        time: 'May 30, 2026 · 2:14 PM',
        body: 'Implemented lazy-loaded `StaffChatModule` with RxJS state store (`ChatStateService`) and socket reconnection backoff. All 42 unit specs pass locally.'
      },
      {
        id: 'c2',
        author: 'github-actions',
        role: 'CI / CD',
        time: 'Aug 11, 2026 · 9:40 AM',
        body: 'All 4 checks passed — Angular Build (38s), ESLint (11s), Karma Unit Tests (42/42), Vercel Preview Ready.'
      }
    ]
  },
  {
    number: 23,
    state: 'open',
    title: 'Add unit tests for frontend services to improve coverage',
    author: 'Copilot',
    authorType: 'bot',
    updatedAt: 'Aug 11, 2026',
    openedAt: 'Aug 10, 2026',
    sourceBranch: 'Jdrew001:copilot/frontend-service-specs',
    targetBranch: 'Jdrew001:development',
    draft: true,
    reviewRequested: true,
    statusNote: 'Review requested',
    unread: false,
    summary:
      'Adds comprehensive HttpTestingController unit test suites for AuthService, MemberDirectoryService, and NotificationPreferencesService.',
    files: [
      {
        id: 'p23-1',
        folder: 'src/app/services',
        name: 'auth.service.spec.ts',
        path: 'src/app/services/auth.service.spec.ts',
        status: 'Added',
        additions: 94,
        deletions: 0,
        hunkHeader: '@@ -0,0 +1,11 @@',
        lines: [
          { oldNum: null, newNum: 1, type: 'add', code: "import { TestBed } from '@angular/core/testing';" },
          { oldNum: null, newNum: 2, type: 'add', code: "import { HttpClientTestingModule, HttpTestingController } from '@angular/common/http/testing';" },
          { oldNum: null, newNum: 3, type: 'add', code: "import { AuthService } from './auth.service';" },
          { oldNum: null, newNum: 4, type: 'add', code: '' },
          { oldNum: null, newNum: 5, type: 'add', code: "describe('AuthService', () => {" },
          { oldNum: null, newNum: 6, type: 'add', code: '  let service: AuthService;' },
          { oldNum: null, newNum: 7, type: 'add', code: '  let httpMock: HttpTestingController;' },
          { oldNum: null, newNum: 8, type: 'add', code: '  beforeEach(() => {' },
          { oldNum: null, newNum: 9, type: 'add', code: '    TestBed.configureTestingModule({ imports: [HttpClientTestingModule] });' },
          { oldNum: null, newNum: 10, type: 'add', code: '  });' },
          { oldNum: null, newNum: 11, type: 'add', code: '});' },
        ]
      },
      {
        id: 'p23-2',
        folder: 'src/app/services',
        name: 'member-directory.service.spec.ts',
        path: 'src/app/services/member-directory.service.spec.ts',
        status: 'Added',
        additions: 78,
        deletions: 0
      }
    ],
    initialComments: [
      {
        id: 'c23-1',
        author: 'Copilot',
        role: 'AI Agent',
        time: 'Aug 11, 2026 · 11:02 AM',
        body: 'Draft PR opened with 172 lines of service test coverage. Ready for initial feedback.'
      }
    ]
  },
  {
    number: 25,
    state: 'open',
    title: 'Add test coverage for core services (16.95% → ~25%)',
    author: 'Copilot',
    authorType: 'bot',
    updatedAt: 'Dec 1, 2025',
    openedAt: 'Dec 1, 2025',
    sourceBranch: 'Jdrew001:copilot/core-services-coverage',
    targetBranch: 'Jdrew001:development',
    draft: true,
    reviewRequested: true,
    statusNote: 'Review requested',
    unread: false,
    summary:
      'Raises statement coverage across core domain services from 16.95% to 25.4% by covering token refresh edge cases and offline queue retries.',
    files: [
      {
        id: 'p25-1',
        folder: 'src/app/core',
        name: 'offline-sync.service.spec.ts',
        path: 'src/app/core/offline-sync.service.spec.ts',
        status: 'Modified',
        additions: 62,
        deletions: 4
      }
    ],
    initialComments: []
  },
  {
    number: 24,
    state: 'open',
    title: 'Add test coverage for Angular frontend services',
    author: 'Copilot',
    authorType: 'bot',
    updatedAt: 'Dec 1, 2025',
    openedAt: 'Dec 1, 2025',
    sourceBranch: 'Jdrew001:copilot/angular-frontend-specs',
    targetBranch: 'Jdrew001:development',
    draft: true,
    reviewRequested: true,
    statusNote: 'Review requested',
    unread: false,
    summary:
      'Configures isolated TestBed harnesses for shared UI pipes and formatting utilities.',
    files: [
      {
        id: 'p24-1',
        folder: 'src/app/shared/pipes',
        name: 'relative-date.pipe.spec.ts',
        path: 'src/app/shared/pipes/relative-date.pipe.spec.ts',
        status: 'Added',
        additions: 45,
        deletions: 0
      }
    ],
    initialComments: []
  },
  {
    number: 22,
    state: 'closed',
    title: 'fix: Prevent duplicate toast notifications on reconnect',
    author: 'Jdrew001',
    authorType: 'user',
    updatedAt: 'Nov 24, 2025',
    openedAt: 'Nov 23, 2025',
    sourceBranch: 'Jdrew001:fix/toast-dedupe',
    targetBranch: 'Jdrew001:development',
    draft: false,
    reviewRequested: false,
    statusNote: 'Merged',
    unread: false,
    summary: 'Deduplicates socket reconnect banners using a 3-second debounce window.',
    files: [
      {
        id: 'p22-1',
        folder: 'src/app/core',
        name: 'toast-manager.service.ts',
        path: 'src/app/core/toast-manager.service.ts',
        status: 'Modified',
        additions: 12,
        deletions: 3
      }
    ],
    initialComments: []
  }
];

function highlightTsLine(code) {
  if (!code) return <span>&nbsp;</span>;
  return code
    .split(/(\b(?:import|from|export|class|const|let|private|readonly|return|new|true|false)\b|'[^']*'|`[^`]*`)/g)
    .map((part, i) => {
      if (/^(import|from|export|class|const|let|private|readonly|return|new)$/.test(part)) {
        return (
          <span key={i} className="text-sky-300 font-medium">
            {part}
          </span>
        );
      }
      if (/^('[^']*'|`[^`]*`)$/.test(part)) {
        return (
          <span key={i} className="text-amber-300">
            {part}
          </span>
        );
      }
      return <span key={i}>{part}</span>;
    });
}

// ============================================================================
// REPOSITORY DATA MODEL (ALL 22 COMMITS & SIDEBAR REFS FROM SCREENSHOT)
// ============================================================================

const REPO_TABS = [
  { id: 'kingdom-flow', name: 'Kingdom Flow', badge: '2', color: 'sky', worktree: false },
  { id: 'faith-tab', name: 'Faith Tab', badge: '2', color: 'purple', worktree: false },
  { id: 'liquid-body', name: 'liquid-body-health', badge: null, color: 'emerald', worktree: false },
  { id: 'trugit', name: 'TruGit', badge: null, color: 'amber', worktree: false },
  { id: 'kingdom-ws', name: 'kingdom-flow-workspace', badge: null, color: 'amber', worktree: true },
  { id: 'frontier', name: 'frontier-life-rdr2', badge: null, color: 'slate', worktree: false },
  { id: 'vitals', name: 'vitals-mod', badge: null, color: 'rose', worktree: false },
];

const SIDEBAR_REFS = {
  folders: [
    {
      name: 'agents',
      branches: [
        { name: 'agents/strict-qa-i-want-you-to-go-through-everything', short: 'strict-qa-i-want-you-to-go-t...', worktree: false },
      ]
    },
    {
      name: 'codex',
      branches: [
        { name: 'codex/automate-issue-triage', short: 'automate-issue-triage', remote: true },
        { name: 'codex/metrics-center', short: 'metrics-center', worktree: false },
      ]
    },
    {
      name: 'feature',
      branches: [
        { name: 'feature/account-closure', short: 'account-closure' },
        { name: 'feature/app-feature-qa', short: 'app-feature-qa' },
        { name: 'feature/appium-dashboard-poc', short: 'appium-dashboard-poc' },
        { name: 'feature/care-ourshep-alignment', short: 'mobile-ourshep-alignment', behind: 1 },
        { name: 'feature/desktop-ipad-redesign', short: 'desktop-ipad-redesign' },
        { name: 'feature/feature-flag-startup-native-qa', short: 'feature-flag-startup-native-qa' },
        { name: 'feature/forms', short: 'forms' },
        { name: 'feature/forms-address-mapping-263', short: 'forms-address-mapping-263' },
        { name: 'feature/forms-completion-236', short: 'forms-completion-236', behind: 2 },
        { name: 'feature/forms-release-acceptance-2026', short: 'forms-release-acceptance-2...' },
        { name: 'feature/messaging-qa-automation', short: 'messaging-qa-automation' },
        { name: 'feature/messaging-saas-task-12', short: 'messaging-saas-task-12' },
        { name: 'feature/mobile-production-qa-process', short: 'mobile-production-qa-process', current: true, worktree: true },
        { name: 'feature/notification-delivery-contract-187', short: 'notification-delivery-contract...', worktree: true, remote: true },
        { name: 'feature/pastoral-care-design-handoff', short: 'pastoral-care-design-handoff' },
        { name: 'feature/qa-automation', short: 'qa-automation' },
        { name: 'feature/remove-automated-qa', short: 'remove-automated-qa' },
        { name: 'feature/remove-automated-qa-local', short: 'remove-automated-qa-local', worktree: true },
        { name: 'feature/shipstack-flags-281', short: 'shipstack-flags-281', worktree: true, remote: true },
        { name: 'feature/unified-care-backlog', short: 'unified-care-backlog', behind: 3, remote: true },
        { name: 'feature/unified-care-backlog-final', short: 'unified-care-backlog-final', worktree: true },
        { name: 'feature/unknown-inbound-senders-197', short: 'unknown-inbound-senders-197', worktree: true, remote: true },
      ]
    }
  ],
  rootBranches: [
    { name: 'main', short: 'main', behind: 12, remote: true }
  ]
};

const CHANGED_FILES_SET_A = [
  { path: '.github/workflows/triage-new-issues.yml', status: 'added', additions: 84, deletions: 0 },
  { path: 'docs/architecture/pastoral-care-integration-analysis.md', status: 'added', additions: 142, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21.zip', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/DESIGN.md', status: 'added', additions: 96, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/README.md', status: 'added', additions: 48, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/505044420160483264.json', status: 'added', additions: 210, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/apply_stitch_edits.cjs', status: 'added', additions: 118, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/build_gallery.py', status: 'added', additions: 165, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/capture-manifest.json', status: 'added', additions: 64, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/complete-head-replacements.txt', status: 'added', additions: 39, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/continuation-brief.txt', status: 'added', additions: 52, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/design-brief.txt', status: 'added', additions: 71, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/exact-component-contract.txt', status: 'added', additions: 88, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/export-audit.html', status: 'added', additions: 162, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/final-component-corrections.txt', status: 'added', additions: 44, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/final-screen-resources.json', status: 'added', additions: 93, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/first-pass/03-form-builder.png', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/first-pass/15-public-form.png', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/first-pass/16-public-validation.png', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/first-pass/submission-confirmation.png', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/screen-index-2026-10-23.jpg', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/screen-source-corrections.txt', status: 'added', additions: 28, deletions: 0 },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/stitch-builder-preview.jpg', status: 'added', additions: 0, deletions: 0, binary: true },
  { path: 'docs/design/forms-stitch-mobile-2026-10-21/fresh-stitch-ui-audit.json', status: 'added', additions: 114, deletions: 0 },
];

const COMMITS = [
  {
    sha: 'c4f19a8',
    parentSha: '83289c2',
    lane: 0,
    activeLanes: [0, 1],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/unified-care-backlog', behind: 3, type: 'branch' },
      { label: 'main', behind: 12, type: 'main' }
    ],
    message: 'Add feedback image for: Unified Care Backlog audit screen',
    author: 'Drew Atkison',
    dateShort: '12/6/2026',
    dateFull: 'Dec 6 at 4:12 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(0, 6),
    totalAdded: 412,
    totalDeleted: 18,
  },
  {
    sha: '83289c2',
    parentSha: '9e08958',
    lane: 1,
    activeLanes: [0, 1],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    isHead: true,
    refs: [
      { label: 'feature/mobile-production-qa-process', type: 'head', worktree: true }
    ],
    message: 'UPdates',
    author: 'Drew Atkison',
    dateShort: '11/30/2026',
    dateFull: 'Nov 30 at 5:47 PM',
    unpushed: true,
    worktreeCheckedOut: true,
    files: CHANGED_FILES_SET_A,
    totalAdded: 1338,
    totalDeleted: 0,
  },
  {
    sha: '9e08958',
    parentSha: '7b41d02',
    lane: 1,
    activeLanes: [0, 1],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs: standardize mobile QA verification checklist & release gates',
    author: 'Drew Atkison',
    dateShort: '10/28/2026',
    dateFull: 'Oct 28 at 2:19 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(1, 9),
    totalAdded: 520,
    totalDeleted: 34,
  },
  {
    sha: '7b41d02',
    parentSha: '5a12e89',
    lane: 1,
    activeLanes: [0, 1],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/remove-automated-qa-local', type: 'worktree', worktree: true }
    ],
    message: 'chore: retire local QA framework runners in favor of cloud matrix',
    author: 'Drew Atkison',
    dateShort: '10/12/2026',
    dateFull: 'Oct 12 at 11:05 AM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(2, 7),
    totalAdded: 112,
    totalDeleted: 489,
  },
  {
    sha: '5a12e89',
    parentSha: '4d90c31',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: 1,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'codex/automate-issue-triage', type: 'remote', remote: true }
    ],
    message: 'Automate Kingdom Flow issue labeling via GitHub Actions workflow',
    author: 'Drew Atkison',
    dateShort: '11/30/2026',
    dateFull: 'Nov 30 at 1:15 PM',
    unpushed: false,
    files: [CHANGED_FILES_SET_A[0]],
    totalAdded: 84,
    totalDeleted: 0,
  },
  {
    sha: '4d90c31',
    parentSha: '3c88a12',
    lane: 0,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'Add feedback image for: Longitudinal care timeline responsive states',
    author: 'Drew Atkison',
    dateShort: '11/30/2026',
    dateFull: 'Nov 30 at 10:42 AM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(16, 20),
    totalAdded: 24,
    totalDeleted: 0,
  },
  {
    sha: '3c88a12',
    parentSha: '2f71b09',
    lane: 0,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: "Add feedback image for: I'm ready for final design signoff on intake",
    author: 'Drew Atkison',
    dateShort: '11/10/2026',
    dateFull: 'Nov 10 at 6:30 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(14, 19),
    totalAdded: 19,
    totalDeleted: 2,
  },
  {
    sha: '2f71b09',
    parentSha: '1e64f55',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/unified-care-backlog-final', type: 'worktree', worktree: true }
    ],
    message: 'docs: record final care backlog reconciliation & state transitions',
    author: 'Drew Atkison',
    dateShort: '11/4/2026',
    dateFull: 'Nov 4 at 8:14 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(1, 5),
    totalAdded: 286,
    totalDeleted: 41,
  },
  {
    sha: '1e64f55',
    parentSha: '0d52c44',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs: consolidate care integration analysis across mobile & web',
    author: 'Drew Atkison',
    dateShort: '11/4/2026',
    dateFull: 'Nov 4 at 7:50 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(1, 4),
    totalAdded: 190,
    totalDeleted: 12,
  },
  {
    sha: '0d52c44',
    parentSha: '9c41b33',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs: preserve approved care schema contracts v2.4',
    author: 'Drew Atkison',
    dateShort: '11/4/2026',
    dateFull: 'Nov 4 at 6:12 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(3, 8),
    totalAdded: 310,
    totalDeleted: 0,
  },
  {
    sha: '9c41b33',
    parentSha: '8b30a22',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/unified-care-backlog', behind: 3, type: 'remote', remote: true }
    ],
    message: 'docs: preserve approved care routing rules & fallback states',
    author: 'Drew Atkison',
    dateShort: '11/4/2026',
    dateFull: 'Nov 4 at 5:04 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(8, 13),
    totalAdded: 175,
    totalDeleted: 9,
  },
  {
    sha: '8b30a22',
    parentSha: '7a19f11',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/notification-delivery-contract-187', type: 'worktree', worktree: true, remote: true }
    ],
    message: 'docs: record scoped notification delivery guarantees & retry backoff',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 9:41 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(10, 15),
    totalAdded: 214,
    totalDeleted: 15,
  },
  {
    sha: '7a19f11',
    parentSha: '6908e00',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: true,
    refs: [],
    message: 'docs: record integrated notification delivery webhook payloads',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 8:20 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(4, 9),
    totalAdded: 148,
    totalDeleted: 22,
  },
  {
    sha: '6908e00',
    parentSha: '5897d99',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs(notifications): record retry dead-letter queue thresholds',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 7:45 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(2, 6),
    totalAdded: 92,
    totalDeleted: 8,
  },
  {
    sha: '5897d99',
    parentSha: '4786c88',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs: record notification transport encryption & signing specs',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 7:10 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(5, 10),
    totalAdded: 134,
    totalDeleted: 0,
  },
  {
    sha: '4786c88',
    parentSha: '3675b77',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs(notifications): record multi-channel fallback priority matrix',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 6:32 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(9, 14),
    totalAdded: 87,
    totalDeleted: 4,
  },
  {
    sha: '3675b77',
    parentSha: '2564a66',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs(notifications): freeze payload schema v1.9 before QA',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 5:50 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(3, 7),
    totalAdded: 64,
    totalDeleted: 11,
  },
  {
    sha: '2564a66',
    parentSha: '1453f55',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs(notifications): record audit trail retention windows',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 5:12 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(11, 15),
    totalAdded: 53,
    totalDeleted: 0,
  },
  {
    sha: '1453f55',
    parentSha: '0342e44',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'docs(notifications): propose alert grouping cadence for mobile',
    author: 'Drew Atkison',
    dateShort: '11/1/2026',
    dateFull: 'Nov 1 at 4:28 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(12, 16),
    totalAdded: 78,
    totalDeleted: 5,
  },
  {
    sha: '0342e44',
    parentSha: 'f231d33',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [],
    message: 'Add feedback image for: Triage drawer swipe gestures',
    author: 'Drew Atkison',
    dateShort: '10/31/2026',
    dateFull: 'Oct 31 at 3:19 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(16, 19),
    totalAdded: 18,
    totalDeleted: 0,
  },
  {
    sha: 'f231d33',
    parentSha: 'e120c22',
    lane: 2,
    activeLanes: [0, 1, 2],
    branchFrom: null,
    mergeTo: null,
    isMerge: false,
    refs: [
      { label: 'feature/shipstack-flags-281', type: 'worktree', worktree: true, remote: true }
    ],
    message: 'docs(flags): scope ShipStack progressive rollout gates',
    author: 'Drew Atkison',
    dateShort: '10/29/2026',
    dateFull: 'Oct 29 at 3:55 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(0, 4),
    totalAdded: 95,
    totalDeleted: 4,
  },
  {
    sha: 'e120c22',
    parentSha: null,
    lane: 2,
    activeLanes: [0, 1],
    branchFrom: null,
    mergeTo: 1,
    isMerge: false,
    refs: [
      { label: 'feature/unknown-inbound-senders-197', type: 'worktree', worktree: true, remote: true }
    ],
    message: 'docs: record unknown sender quarantine & verification UX',
    author: 'Drew Atkison',
    dateShort: '10/27/2026',
    dateFull: 'Oct 27 at 4:10 PM',
    unpushed: false,
    files: CHANGED_FILES_SET_A.slice(11, 16),
    totalAdded: 132,
    totalDeleted: 0,
  }
];

const SAMPLE_DIFF_LINES = [
  { oldNum: null, newNum: 1, type: 'add', content: 'name: Automated Issue Triage & Labeling' },
  { oldNum: null, newNum: 2, type: 'add', content: 'on:' },
  { oldNum: null, newNum: 3, type: 'add', content: '  issues:' },
  { oldNum: null, newNum: 4, type: 'add', content: '    types: [opened, edited, reopened]' },
  { oldNum: null, newNum: 5, type: 'add', content: '' },
  { oldNum: null, newNum: 6, type: 'add', content: 'permissions:' },
  { oldNum: null, newNum: 7, type: 'add', content: '  issues: write' },
  { oldNum: null, newNum: 8, type: 'add', content: '  contents: read' },
  { oldNum: null, newNum: 9, type: 'add', content: '' },
  { oldNum: null, newNum: 10, type: 'add', content: 'jobs:' },
  { oldNum: null, newNum: 11, type: 'add', content: '  classify-and-route:' },
  { oldNum: null, newNum: 12, type: 'add', content: '    runs-on: ubuntu-latest' },
  { oldNum: null, newNum: 13, type: 'add', content: '    steps:' },
  { oldNum: null, newNum: 14, type: 'add', content: '      - name: Evaluate workspace domain tags' },
  { oldNum: null, newNum: 15, type: 'add', content: '        uses: actions/github-script@v7' },
  { oldNum: null, newNum: 16, type: 'add', content: '        with:' },
  { oldNum: null, newNum: 17, type: 'add', content: '          script: |' },
  { oldNum: null, newNum: 18, type: 'add', content: '            const title = context.payload.issue.title.toLowerCase();' },
  { oldNum: null, newNum: 19, type: 'add', content: '            const labels = title.includes("mobile") ? ["area:mobile-qa"] : ["triage:pending"];' },
  { oldNum: null, newNum: 20, type: 'add', content: '            await github.rest.issues.addLabels({ ...context.repo, issue_number: context.issue.number, labels });' },
];

const APPLE_HIG_NOTES = [
  {
    id: 1,
    title: 'Unified 52px macOS Titlebar & Toolbar',
    area: 'macOS Sequoia Window Chrome',
    position: 'top-[42px] left-[280px]',
    before: 'Before: Two stacked web-style toolbars with verbose text labels underneath every icon and heavy yellow accent text.',
    after: 'After: Single-row native macOS titlebar combining traffic lights, sidebar toggle, segmented workspace tabs, breadcrumb path, and crisp 1.5px SF-style toolbar clusters.'
  },
  {
    id: 2,
    title: 'Translucent Source List Sidebar (NSVisualEffectView)',
    area: 'Left Navigation Pane',
    position: 'top-[220px] left-[235px]',
    before: 'Before: Opaque flat background with heavy neon outlines and cramped filter controls.',
    after: 'After: Frosted macOS dark vibrancy material, native Apple search field with ⌘F hint, uppercase tracked section headers, and subtle rounded selection pills.'
  },
  {
    id: 3,
    title: 'Airy Vector Rail Graph & Balanced Columns',
    area: 'Center Commit Stream',
    position: 'top-[255px] left-[495px]',
    before: 'Before: Repetitive 24px fox avatars in the graph column obscured branch topology and crushed commit titles.',
    after: 'After: Precision geometric subway rails with glowing HEAD ring, clean Ref/Tag pills, generous 40px row breathing room, and tabular dates.'
  },
  {
    id: 4,
    title: 'macOS System Settings Grouped Inspector & NSSegmentedControl',
    area: 'Right Inspector & Quick Look Diff',
    position: 'top-[270px] right-[320px]',
    before: 'Before: Clipped directory paths ("docs/design/forms-stitch-...-10-21/") and competing bright yellow/blue badges.',
    after: 'After: Grouped inset worktree card, native NSSegmentedControl (Path | Tree), dimmed parent directory paths with bold filenames, and Quick Look diff sheet.'
  }
];

// ============================================================================
// HELPERS & TREE BUILDER
// ============================================================================

const LANE_COLORS = [
  '#38BDF8', // macOS System Cyan (Lane 0)
  '#34D399', // macOS System Mint/Emerald (Lane 1 - Active Worktree)
  '#818CF8', // macOS System Indigo (Lane 2)
  '#FBBF24', // macOS System Amber (Lane 3)
];

function getFileIcon(filename) {
  if (filename.endsWith('.yml') || filename.endsWith('.yaml') || filename.endsWith('.py') || filename.endsWith('.cjs')) {
    return <FileCode className="w-3.5 h-3.5 text-sky-400 shrink-0" strokeWidth={1.6} />;
  }
  if (filename.endsWith('.json')) {
    return <FileJson className="w-3.5 h-3.5 text-amber-400 shrink-0" strokeWidth={1.6} />;
  }
  if (filename.endsWith('.png') || filename.endsWith('.jpg') || filename.endsWith('.zip')) {
    return <Layers className="w-3.5 h-3.5 text-indigo-400 shrink-0" strokeWidth={1.6} />;
  }
  return <FileText className="w-3.5 h-3.5 text-emerald-400 shrink-0" strokeWidth={1.6} />;
}

function buildFileTree(files) {
  const root = { name: 'root', children: {}, files: [] };
  files.forEach((file) => {
    const parts = file.path.split('/');
    let curr = root;
    for (let i = 0; i < parts.length - 1; i++) {
      const folder = parts[i];
      if (!curr.children[folder]) {
        curr.children[folder] = { name: folder, path: parts.slice(0, i + 1).join('/'), children: {}, files: [] };
      }
      curr = curr.children[folder];
    }
    curr.files.push({ ...file, fileName: parts[parts.length - 1] });
  });
  return root;
}

// ============================================================================
// MAIN APPLICATION COMPONENT (NATIVE macOS SEQUOIA/TAHOE EXPERIENCE)
// ============================================================================

export default function App() {
  // Window & Navigation State
  const [activeTab, setActiveTab] = useState('app');
  const [activeRepoGroup, setActiveRepoGroup] = useState('Kingdom Flow');
  const [workspaceMode, setWorkspaceMode] = useState('diff'); // 'diff' | 'graph' | 'prs'
  const [sidebarView, setSidebarView] = useState('commits'); // 'commits' | 'prs'
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);
  const [refFilter, setRefFilter] = useState('');
  const [toastMessage, setToastMessage] = useState(null);

  // Pull Request Screen State
  const [prStateFilter, setPrStateFilter] = useState('open'); // 'open' | 'closed'
  const [prSearch, setPrSearch] = useState('');
  const [prReviewFilter, setPrReviewFilter] = useState('My review');
  const [selectedPrNumber, setSelectedPrNumber] = useState(34);
  const [prSubTab, setPrSubTab] = useState('files'); // 'conversation' | 'files'
  const [prFileFilter, setPrFileFilter] = useState('');
  const [prFileStatusTab, setPrFileStatusTab] = useState('all'); // 'all' | 'unreviewed'
  const [selectedPrFileId, setSelectedPrFileId] = useState('f1');
  const [collapsedPrFolders, setCollapsedPrFolders] = useState({});
  const [reviewedFileIds, setReviewedFileIds] = useState({});
  const [diffLayoutMode, setDiffLayoutMode] = useState('unified'); // 'unified' | 'split'
  const [wrapDiffLines, setWrapDiffLines] = useState(false);
  const [activeCommentLine, setActiveCommentLine] = useState(null);
  const [lineCommentDraft, setLineCommentDraft] = useState('');
  const [generalCommentDraft, setGeneralCommentDraft] = useState('');
  const [prCommentsMap, setPrCommentsMap] = useState({});
  const [showSubmitReviewPopover, setShowSubmitReviewPopover] = useState(false);
  const [reviewVerdict, setReviewVerdict] = useState('approve');
  const [reviewSummaryDraft, setReviewSummaryDraft] = useState('');

  // Commit File Diff & Merge Commit Inspector State
  const [selectedDiffFileId, setSelectedDiffFileId] = useState('cs-spec');
  const [commitDiffMode, setCommitDiffMode] = useState('split'); // 'split' | 'unified'
  const [commitDiffWrap, setCommitDiffWrap] = useState(false);
  const [showMergeParents, setShowMergeParents] = useState(false);
  const [showRefsPopover, setShowRefsPopover] = useState(false);
  const [commitDiffFileView, setCommitDiffFileView] = useState('path'); // 'path' | 'tree'
  const [commitDiffViewAll, setCommitDiffViewAll] = useState(false);

  // Calm Finder / Xcode Source Control Navigator State
  const [selectedNavRef, setSelectedNavRef] = useState('release');
  const [navSectionsOpen, setNavSectionsOpen] = useState({
    pinned: true,
    local: true,
    remote: true,
    worktrees: false,
    stashes: false,
    tags: false,
  });
  const [expandedRemotePrefixes, setExpandedRemotePrefixes] = useState({
    'folder-feature': false,
    'folder-fix': false,
    'folder-codex': false,
    'folder-copilot': false,
    'folder-devin': false,
  });

  // Commit Graph & Selection State
  const [selectedSha, setSelectedSha] = useState('83289c2');
  const [commitSearch, setCommitSearch] = useState('');

  // Right Inspector State
  const [rightInspectorTab, setRightInspectorTab] = useState('details'); // 'details' | 'files'
  const [fileViewMode, setFileViewMode] = useState('path'); // 'path' | 'tree'
  const [viewAllFiles, setViewAllFiles] = useState(false);
  const [expandedTreeDirs, setExpandedTreeDirs] = useState({
    '.github': true,
    '.github/workflows': true,
    'docs': true,
    'docs/architecture': true,
    'docs/design': true,
    'docs/design/forms-stitch-mobile-2026-10-21': true,
    'docs/design/forms-stitch-mobile-2026-10-21/first-pass': false,
  });

  // Inline Commit Title Edit (for unpushed HEAD "UPdates")
  const [headMessage, setHeadMessage] = useState('UPdates');
  const [isEditingMessage, setIsEditingMessage] = useState(false);
  const [draftMessage, setDraftMessage] = useState('UPdates');

  // Quick Look Diff Sheet, Command Palette & HIG Notes
  const [previewFile, setPreviewFile] = useState(null);
  const [showCommandPalette, setShowCommandPalette] = useState(false);
  const [showDesignNotes, setShowDesignNotes] = useState(false);
  const [activeNoteId, setActiveNoteId] = useState(1);

  // Native macOS Actions Popover Menu & Action Sheets
  const [showActionsMenu, setShowActionsMenu] = useState(false);
  const [activeActionSubmenu, setActiveActionSubmenu] = useState(null); // 'branch' | 'commit' | null
  const [activeActionSheet, setActiveActionSheet] = useState(null); // 'force-push' | 'delete-tag' null
  const [tagToDelete, setTagToDelete] = useState('v2.18.4');
  const [showWorkspaceSwitcher, setShowWorkspaceSwitcher] = useState(false);
  const [workspaceSearch, setWorkspaceSearch] = useState('');
  const [inspectedGroupId, setInspectedGroupId] = useState('Kingdom Flow');
  const [pinnedGroupIds, setPinnedGroupIds] = useState(['Kingdom Flow', 'Client & Health', 'Tools & Mods']);

  // Native macOS Settings Window (⌘,)
  const [showSettingsWindow, setShowSettingsWindow] = useState(false);
  const [settingsTab, setSettingsTab] = useState('general'); // 'general' | 'git' | 'accounts' | 'appearance' | 'shortcuts'
  const [settingsState, setSettingsState] = useState({
    autoFetchInterval: '5m',
    defaultEditor: 'Cursor',
    defaultTerminal: 'Ghostty',
    confirmForcePush: true,
    gitUserName: 'Drew Atkison',
    gitUserEmail: 'drew@kingdomflow.io',
    signCommitsGpg: true,
    gpgKeyId: '4F8A9C21E0B3D112',
    autoPruneOnFetch: true,
    defaultDiffView: 'split',
    fontFamily: 'SF Mono',
    fontSize: 12.5,
    vibrancyIntensity: 'balanced',
    accentColor: '#0A84FF',
  });

  // Native macOS Keyboard Shortcuts (⌘K, ⌘\, ⌘,, Esc)
  useEffect(() => {
    const handleKeyDown = (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setShowCommandPalette((prev) => !prev);
      }
      if ((e.metaKey || e.ctrlKey) && e.key === '\\') {
        e.preventDefault();
        setSidebarCollapsed((prev) => !prev);
      }
      if ((e.metaKey || e.ctrlKey) && e.key === ',') {
        e.preventDefault();
        setShowSettingsWindow((prev) => !prev);
      }
      if (e.key === 'Escape') {
        setPreviewFile(null);
        setShowCommandPalette(false);
        setShowDesignNotes(false);
        setShowSubmitReviewPopover(false);
        setShowRefsPopover(false);
        setActiveCommentLine(null);
        setShowActionsMenu(false);
        setActiveActionSubmenu(null);
        setActiveActionSheet(null);
        setShowSettingsWindow(false);
        setShowWorkspaceSwitcher(false);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  const triggerToast = (msg) => {
    setToastMessage(msg);
    setTimeout(() => setToastMessage(null), 2400);
  };

  // Active Pull Request Derived Data
  const filteredPrs = useMemo(() => {
    return PULL_REQUESTS.filter((pr) => {
      if (pr.state !== prStateFilter) return false;
      if (!prSearch.trim()) return true;
      const q = prSearch.toLowerCase();
      return (
        pr.title.toLowerCase().includes(q) ||
        pr.author.toLowerCase().includes(q) ||
        `#${pr.number}`.includes(q)
      );
    });
  }, [prStateFilter, prSearch]);

  const activePr = useMemo(() => {
    return PULL_REQUESTS.find((p) => p.number === selectedPrNumber) || PULL_REQUESTS[0];
  }, [selectedPrNumber]);

  const activePrFiles = useMemo(() => {
    return activePr.files.filter((f) => {
      if (prFileStatusTab === 'unreviewed' && reviewedFileIds[f.id]) return false;
      if (!prFileFilter.trim()) return true;
      return f.path.toLowerCase().includes(prFileFilter.toLowerCase());
    });
  }, [activePr, prFileStatusTab, prFileFilter, reviewedFileIds]);

  const activePrFile = useMemo(() => {
    return (
      activePr.files.find((f) => f.id === selectedPrFileId) ||
      activePrFiles[0] ||
      activePr.files[0]
    );
  }, [activePr, selectedPrFileId, activePrFiles]);

  const groupedPrFolders = useMemo(() => {
    const groups = [];
    const map = {};
    activePrFiles.forEach((file) => {
      if (!map[file.folder]) {
        map[file.folder] = { folder: file.folder, files: [] };
        groups.push(map[file.folder]);
      }
      map[file.folder].files.push(file);
    });
    return groups;
  }, [activePrFiles]);

  const reviewedCountForPr = useMemo(() => {
    return activePr.files.filter((f) => reviewedFileIds[f.id]).length;
  }, [activePr, reviewedFileIds]);

  const combinedPrComments = useMemo(() => {
    const extra = prCommentsMap[activePr.number] || [];
    return [...activePr.initialComments, ...extra];
  }, [activePr, prCommentsMap]);

  const toggleFileReviewed = (fileId, advanceNext = false) => {
    setReviewedFileIds((prev) => {
      const nextVal = !prev[fileId];
      const updated = { ...prev, [fileId]: nextVal };
      if (nextVal && advanceNext) {
        const nextUnreviewed = activePr.files.find((f) => f.id !== fileId && !updated[f.id]);
        if (nextUnreviewed) {
          setSelectedPrFileId(nextUnreviewed.id);
        }
      }
      return updated;
    });
  };

  const handleJumpNextUnreviewed = () => {
    const currentIndex = activePr.files.findIndex((f) => f.id === activePrFile?.id);
    const ordered = [
      ...activePr.files.slice(currentIndex + 1),
      ...activePr.files.slice(0, currentIndex + 1),
    ];
    const nextFile = ordered.find((f) => !reviewedFileIds[f.id]);
    if (nextFile) {
      setSelectedPrFileId(nextFile.id);
    } else {
      triggerToast('All files in this pull request are reviewed');
    }
  };

  // Active Commit Object
  const selectedCommit = useMemo(() => {
    const found = COMMITS.find((c) => c.sha === selectedSha) || COMMITS[1];
    if (found.sha === '83289c2') {
      return { ...found, message: headMessage };
    }
    return found;
  }, [selectedSha, headMessage]);

  // Filtered Commits
  const filteredCommits = useMemo(() => {
    const base = COMMITS.map((c) => (c.sha === '83289c2' ? { ...c, message: headMessage } : c));
    if (!commitSearch.trim()) return base;
    const q = commitSearch.toLowerCase();
    return base.filter(
      (c) =>
        c.message.toLowerCase().includes(q) ||
        c.sha.toLowerCase().includes(q) ||
        c.refs.some((r) => r.label.toLowerCase().includes(q))
    );
  }, [commitSearch, headMessage]);

  // Filtered Calm Finder/Xcode Navigator Data
  const filteredCalmNav = useMemo(() => {
    const q = refFilter.trim().toLowerCase();
    const matchText = (txt) => !q || txt.toLowerCase().includes(q);
    return {
      pinned: CALM_NAV_MODEL.pinned.filter((item) => matchText(item.label)),
      local: CALM_NAV_MODEL.localBranches.filter((item) => matchText(item.label)),
      remoteTop: CALM_NAV_MODEL.remoteTopBranches.filter((item) => matchText(item.label)),
      remoteFolders: CALM_NAV_MODEL.remoteFolders
        .map((folder) => {
          const matchingItems = folder.items.filter((i) => matchText(i));
          const prefixMatches = matchText(folder.prefix);
          return {
            ...folder,
            items: prefixMatches && matchingItems.length === 0 ? folder.items : matchingItems,
            visible: prefixMatches || matchingItems.length > 0,
          };
        })
        .filter((f) => f.visible),
      worktrees: CALM_NAV_MODEL.worktrees.filter((w) => matchText(w.name) || matchText(w.branch)),
      stashes: CALM_NAV_MODEL.stashes.filter((s) => matchText(s.label) || matchText(s.id)),
      tags: CALM_NAV_MODEL.tags.filter((t) => matchText(t.name)),
    };
  }, [refFilter]);

  const renderCalmSourceList = (currentViewContext) => {
    const repoName = currentViewContext === 'diff' ? 'angular-structure-app' : 'kingdom-flow-workspace';
    const repoPath =
      currentViewContext === 'diff'
        ? '/Users/drewatkison/Documents/angular-structure-app'
        : '/Users/drewatkison/Documents/kingdom-flow-workspace';

    const toggleSection = (key) =>
      setNavSectionsOpen((prev) => ({ ...prev, [key]: !prev[key] }));

    const handleSelectBranch = (label, targetSha) => {
      setSelectedNavRef(label);
      if (targetSha) setSelectedSha(targetSha);
      triggerToast(`Selected ${label}`);
    };

    return (
      <aside className="w-[240px] bg-[#16181D]/90 backdrop-blur-2xl border-r border-white/[0.06] flex flex-col shrink-0">
        {/* Top Controls: Sleek Apple Search Field + Unified NSSegmentedControl */}
        <div className="p-2.5 space-y-2 border-b border-white/[0.05]">
          <div className="relative flex items-center">
            <Search
              className="w-3.5 h-3.5 text-white/35 absolute left-2.5 pointer-events-none"
              strokeWidth={1.6}
            />
            <input
              type="text"
              value={refFilter}
              onChange={(e) => setRefFilter(e.target.value)}
              placeholder="Filter branches…"
              className="w-full bg-black/25 border border-white/[0.06] focus:border-[#0A84FF]/60 rounded-[7px] pl-8 pr-8 py-1 text-[12px] text-white placeholder-white/35 focus:outline-none transition-colors duration-150"
            />
            {refFilter ? (
              <button
                onClick={() => setRefFilter('')}
                className="absolute right-2 text-white/40 hover:text-white transition-colors"
              >
                <X className="w-3 h-3" />
              </button>
            ) : (
              <kbd className="absolute right-2 font-mono text-[9.5px] text-white/35 pointer-events-none">
                ⌘F
              </kbd>
            )}
          </div>

          {/* Native macOS NSSegmentedControl (Commits | Pull Requests) */}
          <div className="grid grid-cols-2 bg-black/35 p-0.5 rounded-[7px] border border-white/[0.06]">
            <button
              onClick={() => {
                setSidebarView('commits');
                if (workspaceMode === 'prs') {
                  setWorkspaceMode('diff');
                }
              }}
              className={`py-1 rounded-[5px] text-[11.5px] font-medium transition-all duration-150 ${
                workspaceMode !== 'prs'
                  ? 'bg-white/[0.12] text-white shadow-[0_1px_2px_rgba(0,0,0,0.35)]'
                  : 'text-white/50 hover:text-white/80'
              }`}
            >
              Commits
            </button>
            <button
              onClick={() => {
                setSidebarView('prs');
                setWorkspaceMode('prs');
              }}
              className={`py-1 rounded-[5px] text-[11.5px] font-medium flex items-center justify-center gap-1.5 transition-all duration-150 ${
                workspaceMode === 'prs'
                  ? 'bg-white/[0.12] text-white shadow-[0_1px_2px_rgba(0,0,0,0.35)]'
                  : 'text-white/50 hover:text-white/80'
              }`}
            >
              <span>Pull Requests</span>
              <span className="px-1.5 py-0 rounded-full text-[10px] font-mono bg-white/[0.08] text-white/75">
                4
              </span>
            </button>
          </div>
        </div>

        {/* Calm Finder / Xcode Source Control Navigator Tree */}
        <div className="flex-1 overflow-y-auto px-2 py-2.5 space-y-4">
          {/* 1. PINNED */}
          {filteredCalmNav.pinned.length > 0 && (
            <div className="space-y-0.5">
              <button
                onClick={() => toggleSection('pinned')}
                className="group w-full flex items-center justify-between px-2 py-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40 hover:text-white/65 transition-colors duration-150"
              >
                <span className="flex items-center gap-1">
                  <span>Pinned</span>
                  <ChevronDown
                    className={`w-3 h-3 opacity-0 group-hover:opacity-100 transition-all duration-150 ${
                      navSectionsOpen.pinned ? '' : '-rotate-90'
                    }`}
                    strokeWidth={1.75}
                  />
                </span>
              </button>

              {navSectionsOpen.pinned && (
                <div className="space-y-0.5">
                  {filteredCalmNav.pinned.map((item) => {
                    const isSelected = selectedNavRef === item.label;
                    return (
                      <button
                        key={item.id}
                        onClick={() => handleSelectBranch(item.label, item.targetSha)}
                        className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-[6px] text-[12.5px] transition-all duration-150 ${
                          isSelected
                            ? 'bg-[#0A84FF]/18 text-[#64B5FF] font-medium'
                            : 'text-white/75 hover:text-white hover:bg-white/[0.05]'
                        }`}
                      >
                        <span className="flex items-center gap-2 min-w-0">
                          <GitBranch
                            className={`w-3.5 h-3.5 shrink-0 ${
                              isSelected ? 'text-[#64B5FF]' : 'text-white/40'
                            }`}
                            strokeWidth={1.6}
                          />
                          <span className="truncate">{item.label}</span>
                        </span>
                        {item.status ? (
                          <span className="text-[10px] font-mono font-medium text-[#64B5FF]/90 shrink-0">
                            {item.status}
                          </span>
                        ) : item.behind ? (
                          <span className="text-[10.5px] font-mono text-white/35 tabular-nums shrink-0">
                            ↓{item.behind}
                          </span>
                        ) : null}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          )}

          {/* 2. LOCAL */}
          <div className="space-y-0.5">
            <button
              onClick={() => toggleSection('local')}
              className="group w-full flex items-center justify-between px-2 py-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40 hover:text-white/65 transition-colors duration-150"
            >
              <span className="flex items-center gap-1">
                <span>Local</span>
                <ChevronDown
                  className={`w-3 h-3 opacity-0 group-hover:opacity-100 transition-all duration-150 ${
                    navSectionsOpen.local ? '' : '-rotate-90'
                  }`}
                  strokeWidth={1.75}
                />
              </span>
              <span className="font-mono text-[10.5px] font-normal text-white/35 tabular-nums">
                {CALM_NAV_MODEL.localCount}
              </span>
            </button>

            {navSectionsOpen.local && (
              <div className="space-y-0.5">
                {filteredCalmNav.local.map((item) => {
                  const isSelected = selectedNavRef === item.label;
                  return (
                    <button
                      key={item.id}
                      title={item.label}
                      onClick={() => handleSelectBranch(item.label, item.targetSha)}
                      className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-[6px] text-[12.5px] transition-all duration-150 ${
                        isSelected
                          ? 'bg-white/[0.09] text-white font-medium'
                          : 'text-white/70 hover:text-white hover:bg-white/[0.05]'
                      }`}
                    >
                      <span className="flex items-center gap-2 min-w-0">
                        <GitBranch
                          className={`w-3.5 h-3.5 shrink-0 ${
                            isSelected ? 'text-[#64B5FF]' : 'text-white/35'
                          }`}
                          strokeWidth={1.6}
                        />
                        <span className="truncate">{item.label}</span>
                      </span>
                      {item.status ? (
                        <Check className="w-3.5 h-3.5 text-emerald-400 shrink-0" strokeWidth={2} />
                      ) : item.behind ? (
                        <span className="text-[10.5px] font-mono text-white/35 tabular-nums shrink-0">
                          ↓{item.behind}
                        </span>
                      ) : null}
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          {/* 3. REMOTE · ORIGIN */}
          <div className="space-y-0.5">
            <button
              onClick={() => toggleSection('remote')}
              className="group w-full flex items-center justify-between px-2 py-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40 hover:text-white/65 transition-colors duration-150"
            >
              <span className="flex items-center gap-1">
                <span>Remote · Origin</span>
                <ChevronDown
                  className={`w-3 h-3 opacity-0 group-hover:opacity-100 transition-all duration-150 ${
                    navSectionsOpen.remote ? '' : '-rotate-90'
                  }`}
                  strokeWidth={1.75}
                />
              </span>
              <span className="font-mono text-[10.5px] font-normal text-white/35 tabular-nums">
                {CALM_NAV_MODEL.remoteCount}
              </span>
            </button>

            {navSectionsOpen.remote && (
              <div className="space-y-0.5">
                {/* Key Remote Branches */}
                {filteredCalmNav.remoteTop.map((item) => {
                  const isSelected = selectedNavRef === item.label;
                  return (
                    <button
                      key={item.id}
                      onClick={() => handleSelectBranch(item.label, item.targetSha)}
                      className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-[6px] text-[12.5px] transition-all duration-150 ${
                        isSelected
                          ? 'bg-white/[0.09] text-white font-medium'
                          : 'text-white/70 hover:text-white hover:bg-white/[0.05]'
                      }`}
                    >
                      <span className="flex items-center gap-2 min-w-0">
                        <Globe
                          className={`w-3.5 h-3.5 shrink-0 ${
                            isSelected ? 'text-[#64B5FF]' : 'text-white/35'
                          }`}
                          strokeWidth={1.6}
                        />
                        <span className="truncate">{item.label.replace('origin/', '')}</span>
                      </span>
                      {item.active && (
                        <span className="w-1.5 h-1.5 rounded-full bg-emerald-400 shrink-0" />
                      )}
                    </button>
                  );
                })}

                {/* Clean Collapsible Folder Groups (feature/ (24), fix/ (18), etc.) */}
                {filteredCalmNav.remoteFolders.map((folder) => {
                  const isExpanded = !!expandedRemotePrefixes[folder.id] || Boolean(refFilter.trim());
                  return (
                    <div key={folder.id} className="space-y-0.5">
                      <button
                        onClick={() =>
                          setExpandedRemotePrefixes((prev) => ({
                            ...prev,
                            [folder.id]: !isExpanded,
                          }))
                        }
                        className="w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-[6px] text-[12.5px] text-white/70 hover:text-white hover:bg-white/[0.05] transition-colors duration-150"
                      >
                        <span className="flex items-center gap-2 min-w-0">
                          <Folder className="w-3.5 h-3.5 text-white/35 shrink-0" strokeWidth={1.6} />
                          <span className="truncate">{folder.prefix}</span>
                        </span>
                        <span className="flex items-center gap-1 text-[10.5px] font-mono text-white/35 tabular-nums shrink-0">
                          <span>{folder.count}</span>
                          <ChevronRight
                            className={`w-3 h-3 transition-transform duration-150 ${
                              isExpanded ? 'rotate-90 text-white/55' : ''
                            }`}
                            strokeWidth={1.75}
                          />
                        </span>
                      </button>

                      {isExpanded && (
                        <div className="pl-4 space-y-0.5">
                          {folder.items.map((fullBranch) => {
                            const shortName = fullBranch.replace(folder.prefix, '');
                            const isSelected = selectedNavRef === fullBranch;
                            return (
                              <button
                                key={fullBranch}
                                title={fullBranch}
                                onClick={() => handleSelectBranch(fullBranch, '83289c2')}
                                className={`w-full flex items-center gap-2 px-2.5 py-1 rounded-[6px] text-[12px] text-left transition-colors duration-150 ${
                                  isSelected
                                    ? 'bg-white/[0.09] text-white font-medium'
                                    : 'text-white/60 hover:text-white hover:bg-white/[0.05]'
                                }`}
                              >
                                <span className="truncate">{shortName}</span>
                              </button>
                            );
                          })}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
          </div>

          <div className="h-[1px] bg-white/[0.05] mx-1" />

          {/* 4. WORKTREES, STASHES & TAGS (Calm Single-Line Docked Rows) */}
          <div className="space-y-1">
            {/* WORKTREES */}
            <div>
              <button
                onClick={() => toggleSection('worktrees')}
                className="group w-full flex items-center justify-between px-2.5 py-1.5 rounded-[6px] text-[12px] text-white/65 hover:text-white hover:bg-white/[0.05] transition-colors duration-150"
              >
                <span className="flex items-center gap-2">
                  <Laptop className="w-3.5 h-3.5 text-white/35" strokeWidth={1.6} />
                  <span>Worktrees</span>
                </span>
                <span className="flex items-center gap-1 font-mono text-[10.5px] text-white/35 tabular-nums">
                  <span>{CALM_NAV_MODEL.worktreesCount}</span>
                  <ChevronRight
                    className={`w-3 h-3 transition-transform duration-150 ${
                      navSectionsOpen.worktrees ? 'rotate-90 text-white/55' : ''
                    }`}
                  />
                </span>
              </button>
              {navSectionsOpen.worktrees && (
                <div className="pl-4 pt-0.5 space-y-0.5">
                  {filteredCalmNav.worktrees.map((wt) => (
                    <button
                      key={wt.name}
                      onClick={() => triggerToast(`Switched worktree: ${wt.name}`)}
                      className="w-full flex items-center justify-between px-2.5 py-1 rounded-[6px] text-[11.5px] text-white/65 hover:text-white hover:bg-white/[0.05] text-left"
                    >
                      <span className="truncate">{wt.name}</span>
                      {wt.active && <Check className="w-3 h-3 text-emerald-400 shrink-0" />}
                    </button>
                  ))}
                </div>
              )}
            </div>

            {/* STASHES */}
            <div>
              <button
                onClick={() => toggleSection('stashes')}
                className="group w-full flex items-center justify-between px-2.5 py-1.5 rounded-[6px] text-[12px] text-white/65 hover:text-white hover:bg-white/[0.05] transition-colors duration-150"
              >
                <span className="flex items-center gap-2">
                  <Archive className="w-3.5 h-3.5 text-white/35" strokeWidth={1.6} />
                  <span>Stashes</span>
                </span>
                <span className="flex items-center gap-1 font-mono text-[10.5px] text-white/35 tabular-nums">
                  <span>{CALM_NAV_MODEL.stashesCount}</span>
                  <ChevronRight
                    className={`w-3 h-3 transition-transform duration-150 ${
                      navSectionsOpen.stashes ? 'rotate-90 text-white/55' : ''
                    }`}
                  />
                </span>
              </button>
              {navSectionsOpen.stashes && (
                <div className="pl-4 pt-0.5 space-y-0.5">
                  {filteredCalmNav.stashes.map((st) => (
                    <button
                      key={st.id}
                      onClick={() => triggerToast(`Previewing ${st.id}`)}
                      className="w-full px-2.5 py-1 rounded-[6px] text-[11.5px] text-white/60 hover:text-white hover:bg-white/[0.05] truncate text-left"
                    >
                      {st.label}
                    </button>
                  ))}
                </div>
              )}
            </div>

            {/* TAGS */}
            <div>
              <button
                onClick={() => toggleSection('tags')}
                className="group w-full flex items-center justify-between px-2.5 py-1.5 rounded-[6px] text-[12px] text-white/65 hover:text-white hover:bg-white/[0.05] transition-colors duration-150"
              >
                <span className="flex items-center gap-2">
                  <Tag className="w-3.5 h-3.5 text-white/35" strokeWidth={1.6} />
                  <span>Tags</span>
                </span>
                <span className="flex items-center gap-1 font-mono text-[10.5px] text-white/35 tabular-nums">
                  <span>{CALM_NAV_MODEL.tagsCount}</span>
                  <ChevronRight
                    className={`w-3 h-3 transition-transform duration-150 ${
                      navSectionsOpen.tags ? 'rotate-90 text-white/55' : ''
                    }`}
                  />
                </span>
              </button>
              {navSectionsOpen.tags && (
                <div className="pl-4 pt-0.5 space-y-0.5">
                  {filteredCalmNav.tags.map((tg) => (
                    <button
                      key={tg.name}
                      onClick={() => triggerToast(`Tag ${tg.name} (${tg.commit})`)}
                      className="w-full flex items-center justify-between px-2.5 py-1 rounded-[6px] font-mono text-[11.5px] text-white/65 hover:text-white hover:bg-white/[0.05]"
                    >
                      <span>{tg.name}</span>
                      <span className="text-[10px] text-white/35">{tg.commit}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>

        {/* Minimalist Single-Line Repository Footer */}
        <button
          onClick={() => triggerToast(`Copied ${repoPath}`)}
          title={`${repoPath} — Click to copy path`}
          className="px-3 py-2.5 border-t border-white/[0.06] bg-black/15 hover:bg-white/[0.04] flex items-center justify-between gap-2 text-left transition-colors duration-150 group"
        >
          <span className="flex items-center gap-2 min-w-0">
            <Folder className="w-3.5 h-3.5 text-white/40 group-hover:text-white/70 shrink-0" strokeWidth={1.6} />
            <span className="text-[11.5px] font-medium text-white/75 group-hover:text-white truncate">
              {repoName}
            </span>
          </span>
          <span className="text-[10.5px] text-white/40 shrink-0">Synced 1m ago</span>
        </button>
      </aside>
    );
  };

  const displayedFiles = useMemo(() => {
    return viewAllFiles ? selectedCommit.files : selectedCommit.files.slice(0, 18);
  }, [selectedCommit, viewAllFiles]);

  const fileTree = useMemo(() => buildFileTree(displayedFiles), [displayedFiles]);

  // Recursive macOS Outline Tree Renderer
  const renderTreeNodes = (node, depth = 0) => {
    const dirKeys = Object.keys(node.children).sort();
    return (
      <>
        {dirKeys.map((dirKey) => {
          const dir = node.children[dirKey];
          const isOpen = expandedTreeDirs[dir.path] ?? true;
          return (
            <div key={dir.path}>
              <button
                onClick={() => setExpandedTreeDirs((prev) => ({ ...prev, [dir.path]: !isOpen }))}
                style={{ paddingLeft: `${depth * 14 + 8}px` }}
                className="w-full flex items-center gap-1.5 py-1.5 pr-2 text-left text-[12px] text-white/75 hover:bg-white/[0.06] rounded-md transition-colors"
              >
                {isOpen ? (
                  <ChevronDown className="w-3 h-3 text-white/40 shrink-0" strokeWidth={1.75} />
                ) : (
                  <ChevronRight className="w-3 h-3 text-white/40 shrink-0" strokeWidth={1.75} />
                )}
                {isOpen ? (
                  <FolderOpen className="w-3.5 h-3.5 text-sky-400/85 shrink-0" strokeWidth={1.6} />
                ) : (
                  <Folder className="w-3.5 h-3.5 text-sky-400/85 shrink-0" strokeWidth={1.6} />
                )}
                <span className="font-mono text-[11.5px] text-white/80 truncate">{dir.name}</span>
              </button>
              {isOpen && renderTreeNodes(dir, depth + 1)}
            </div>
          );
        })}
        {node.files.map((file) => (
          <button
            key={file.path}
            onClick={() => setPreviewFile(file)}
            style={{ paddingLeft: `${depth * 14 + 22}px` }}
            className="w-full flex items-center justify-between gap-2 py-1.5 pr-2.5 text-left hover:bg-white/[0.06] rounded-md transition-colors group"
          >
            <div className="flex items-center gap-2 min-w-0">
              {getFileIcon(file.fileName)}
              <span className="font-mono text-[11.5px] text-white/95 group-hover:text-sky-300 truncate">
                {file.fileName}
              </span>
            </div>
            <span className="inline-flex items-center justify-center w-4 h-4 rounded text-[10px] font-mono font-semibold bg-emerald-500/15 text-emerald-400 shrink-0">
              A
            </span>
          </button>
        ))}
      </>
    );
  };

  // Data for Commit 37108c6 (image_474467.png)
  const COMMIT_37108C6 = {
    sha: '37108c6',
    parentSha: '80b87fd',
    secondParentSha: '4c91e2a',
    title: 'Merge pull request #108 from Jdrew001/feature/email-studio-picker-escape',
    body: 'Keep Email Studio open when escaping a dropdown',
    author: 'Drew Atkison',
    dateFull: 'Nov 25 at 4:47 PM',
    branch: 'release',
    files: [
      {
        id: 'cs-spec',
        dir: 'src/app/shared/components/custom-select/',
        name: 'custom-select.component.spec.ts',
        path: 'src/app/shared/components/custom-select/custom-select.component.spec.ts',
        status: 'Modified',
        additions: 8,
        deletions: 0,
        hunkHeader: "@@ -100,6 +100,14 @@ describe('CustomSelectComponent', () => {",
        splitRows: [
          {
            leftNum: 100,
            leftCode: "  expect(picker.selectedOption?.value).toBe('right');",
            rightNum: 100,
            rightCode: "  expect(picker.selectedOption?.value).toBe('right');",
            type: 'context',
          },
          {
            leftNum: 101,
            leftCode: '  expect(picker.isOpen).toBe(false);',
            rightNum: 101,
            rightCode: '  expect(picker.isOpen).toBe(false);',
            type: 'context',
          },
          {
            leftNum: 102,
            leftCode: "  expect(document.activeElement).toBe(host.querySelector('.select-header'));",
            rightNum: 102,
            rightCode: "  expect(document.activeElement).toBe(host.querySelector('.select-header'));",
            type: 'context',
          },
          { leftNum: null, leftCode: '', rightNum: 103, rightCode: '', type: 'add' },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 104,
            rightCode: "  picker.onTriggerKey(new KeyboardEvent('keydown', { key: 'ArrowDown' }));",
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 105,
            rightCode: '  vi.runOnlyPendingTimers();',
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 106,
            rightCode: "  const escape = new KeyboardEvent('keydown', { key: 'Escape', cancelable: true });",
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 107,
            rightCode: '  picker.onEscapeKey(escape);',
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 108,
            rightCode: '  expect(escape.defaultPrevented).toBe(true);',
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 109,
            rightCode: '  expect(picker.isOpen).toBe(false);',
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 110,
            rightCode: "  expect(document.activeElement).toBe(host.querySelector('.select-header'));",
            type: 'add',
          },
          {
            leftNum: 103,
            leftCode: '} finally {',
            rightNum: 111,
            rightCode: '} finally {',
            type: 'context',
          },
          {
            leftNum: 104,
            leftCode: '  picker.ngOnDestroy();',
            rightNum: 112,
            rightCode: '  picker.ngOnDestroy();',
            type: 'context',
          },
          {
            leftNum: 105,
            leftCode: '  host.remove();',
            rightNum: 113,
            rightCode: '  host.remove();',
            type: 'context',
          },
        ],
      },
      {
        id: 'cs-ts',
        dir: 'src/app/shared/components/custom-select/',
        name: 'custom-select.component.ts',
        path: 'src/app/shared/components/custom-select/custom-select.component.ts',
        status: 'Modified',
        additions: 5,
        deletions: 1,
        hunkHeader: '@@ -184,7 +184,11 @@ export class CustomSelectComponent implements OnDestroy {',
        splitRows: [
          {
            leftNum: 184,
            leftCode: '  @HostListener(\'keydown.escape\', [\'$event\'])',
            rightNum: 184,
            rightCode: '  @HostListener(\'keydown.escape\', [\'$event\'])',
            type: 'context',
          },
          {
            leftNum: 185,
            leftCode: '  onEscapeKey(event: KeyboardEvent): void {',
            rightNum: 185,
            rightCode: '  onEscapeKey(event: KeyboardEvent): void {',
            type: 'context',
          },
          {
            leftNum: 186,
            leftCode: '    if (!this.isOpen) return;',
            rightNum: 186,
            rightCode: '    if (!this.isOpen) return;',
            type: 'context',
          },
          {
            leftNum: 187,
            leftCode: '    this.closeDropdown();',
            rightNum: 187,
            rightCode: '    event.preventDefault();',
            type: 'modify',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 188,
            rightCode: '    event.stopPropagation();',
            type: 'add',
          },
          {
            leftNum: null,
            leftCode: '',
            rightNum: 189,
            rightCode: '    this.closeDropdown();',
            type: 'add',
          },
          {
            leftNum: 188,
            leftCode: '  }',
            rightNum: 190,
            rightCode: '  }',
            type: 'context',
          },
        ],
      },
    ],
  };

  const activeCommitDiffFile =
    COMMIT_37108C6.files.find((f) => f.id === selectedDiffFileId) || COMMIT_37108C6.files[0];

  const activeWorkspaceTab =
    PR_WORKSPACE_TABS.find((t) => t.id === activeTab) || PR_WORKSPACE_TABS[1];

  return (
    <div className="min-h-screen bg-[#090B0E] text-[#F5F5F7] font-sans antialiased selection:bg-[#0A84FF]/30 selection:text-white flex flex-col">
      {/* Native macOS Floating Notification Banner */}
      {toastMessage && (
        <div className="fixed bottom-10 left-1/2 -translate-x-1/2 z-50 px-4 py-2 rounded-full bg-[#1C1F26]/90 backdrop-blur-2xl border border-white/[0.14] text-[12px] font-medium text-white shadow-[0_12px_36px_rgba(0,0,0,0.65)] flex items-center gap-2 transition-all">
          <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
          <span>{toastMessage}</span>
        </div>
      )}

      {/* Main macOS Application Window Container */}
      <div className="flex-1 flex flex-col h-screen overflow-hidden bg-[#101216] border border-white/[0.08] shadow-[0_32px_90px_rgba(0,0,0,0.85)]">
        {/* ===================================================================
            1. DECLUTTERED UNIFIED 48px macOS TITLEBAR & TOOLBAR
        =================================================================== */}
        <header className="h-[48px] bg-[#16181D]/90 backdrop-blur-2xl border-b border-white/[0.06] px-3.5 flex items-center justify-between gap-4 select-none shrink-0 z-30">
          {/* Left Cluster: Traffic Lights + Sidebar Toggle + Workspace Group Switcher */}
          <div className="flex items-center gap-2.5 min-w-0">
            {/* Native macOS Window Traffic Lights */}
            <div className="flex items-center gap-2 pr-1 shrink-0">
              <span className="w-3 h-3 rounded-full bg-[#FF5F57] ring-1 ring-black/30 hover:brightness-110 transition-all cursor-pointer" />
              <span className="w-3 h-3 rounded-full bg-[#FEBC2E] ring-1 ring-black/30 hover:brightness-110 transition-all cursor-pointer" />
              <span className="w-3 h-3 rounded-full bg-[#28C840] ring-1 ring-black/30 hover:brightness-110 transition-all cursor-pointer" />
            </div>

            {/* Sidebar Collapse Button (⌘\) */}
            <button
              onClick={() => setSidebarCollapsed((prev) => !prev)}
              title="Toggle Sidebar (⌘\)"
              className={`p-1.5 rounded-lg transition-colors shrink-0 ${
                sidebarCollapsed
                  ? 'bg-white/[0.1] text-white'
                  : 'text-white/50 hover:text-white hover:bg-white/[0.06]'
              }`}
            >
              <PanelLeft className="w-4 h-4" strokeWidth={1.6} />
            </button>

            <div className="h-4 w-[1px] bg-white/[0.08] shrink-0" />

            {/* Clean Apple-Style Workspace Group & Repository Popover Switcher */}
            <div className="relative">
              <button
                onClick={() => {
                  setShowWorkspaceSwitcher((prev) => {
                    const next = !prev;
                    if (next) {
                      setInspectedGroupId(activeRepoGroup);
                      setWorkspaceSearch('');
                    }
                    return next;
                  });
                }}
                className={`flex items-center gap-2 px-2.5 py-1.5 rounded-lg transition-colors ${
                  showWorkspaceSwitcher
                    ? 'bg-white/[0.11] text-white'
                    : 'hover:bg-white/[0.06] text-white/90'
                }`}
              >
                <span className="inline-flex items-center gap-1.5 px-1.5 py-0.5 rounded-md bg-white/[0.07] text-[11px] font-medium text-white/80">
                  <Layers className="w-3 h-3 text-[#64B5FF]" strokeWidth={1.75} />
                  <span>{activeRepoGroup}</span>
                </span>
                <span className="text-[13px] font-semibold tracking-tight truncate max-w-[160px]">
                  {activeWorkspaceTab.name}
                </span>
                <span className="text-white/30 text-[12px]">/</span>
                <span className="font-mono text-[12px] text-white/55 truncate max-w-[160px]">
                  {workspaceMode === 'prs'
                    ? `PR #${activePr.number}`
                    : workspaceMode === 'diff'
                    ? 'release'
                    : 'mobile-production-qa'}
                </span>
                <ChevronDown
                  className={`w-3.5 h-3.5 text-white/45 transition-transform duration-150 ${
                    showWorkspaceSwitcher ? 'rotate-180 text-white' : ''
                  }`}
                  strokeWidth={1.75}
                />
              </button>

              {showWorkspaceSwitcher && (
                <>
                  <div
                    onClick={() => setShowWorkspaceSwitcher(false)}
                    className="fixed inset-0 z-40"
                  />
                  <div className="absolute left-0 top-10 w-[460px] bg-[#1C1F26]/95 backdrop-blur-2xl border border-white/[0.14] rounded-2xl shadow-[0_24px_60px_rgba(0,0,0,0.85)] z-50 overflow-hidden flex flex-col">
                    {/* Top Search Bar: Instant Filter Across All Groups & Repos */}
                    <div className="p-2.5 border-b border-white/[0.07] flex items-center gap-2 bg-white/[0.02]">
                      <Search className="w-3.5 h-3.5 text-white/40 shrink-0 ml-1" strokeWidth={1.7} />
                      <input
                        type="text"
                        autoFocus
                        value={workspaceSearch}
                        onChange={(e) => setWorkspaceSearch(e.target.value)}
                        placeholder={`Filter ${REPO_GROUPS.length} groups or ${PR_WORKSPACE_TABS.length} repositories…`}
                        className="flex-1 bg-transparent text-[12.5px] text-white placeholder-white/35 focus:outline-none"
                      />
                      {workspaceSearch && (
                        <button
                          onClick={() => setWorkspaceSearch('')}
                          className="p-0.5 text-white/40 hover:text-white"
                        >
                          <X className="w-3.5 h-3.5" />
                        </button>
                      )}
                    </div>

                    {workspaceSearch.trim() ? (
                      /* Flat Instant Search Results When Filtering */
                      <div className="max-h-[300px] overflow-y-auto p-2 space-y-1">
                        {PR_WORKSPACE_TABS.filter(
                          (t) =>
                            t.name.toLowerCase().includes(workspaceSearch.toLowerCase()) ||
                            t.group.toLowerCase().includes(workspaceSearch.toLowerCase())
                        ).map((tab) => {
                          const isCurrent = tab.id === activeTab;
                          return (
                            <button
                              key={tab.id}
                              onClick={() => {
                                setActiveTab(tab.id);
                                setActiveRepoGroup(tab.group);
                                setShowWorkspaceSwitcher(false);
                                if (tab.id === 'faith-tab') {
                                  setWorkspaceMode('prs');
                                  setSidebarView('prs');
                                } else if (tab.id === 'kingdom-ws') {
                                  setWorkspaceMode('graph');
                                  setSidebarView('commits');
                                } else if (tab.id === 'app') {
                                  setWorkspaceMode('diff');
                                  setSidebarView('commits');
                                }
                              }}
                              className={`w-full flex items-center justify-between px-2.5 py-2 rounded-lg text-[12.5px] transition-colors ${
                                isCurrent
                                  ? 'bg-[#0A84FF] text-white font-medium'
                                  : 'text-white/85 hover:bg-white/[0.07]'
                              }`}
                            >
                              <span className="flex items-center gap-2 min-w-0">
                                <GitBranch
                                  className={`w-3.5 h-3.5 shrink-0 ${
                                    isCurrent ? 'text-white' : 'text-white/40'
                                  }`}
                                  strokeWidth={1.6}
                                />
                                <span className="truncate">{tab.name}</span>
                              </span>
                              <span
                                className={`text-[11px] px-2 py-0.5 rounded-md ${
                                  isCurrent
                                    ? 'bg-white/20 text-white'
                                    : 'bg-white/[0.05] text-white/45'
                                }`}
                              >
                                {tab.group}
                              </span>
                            </button>
                          );
                        })}
                      </div>
                    ) : (
                      /* Two-Column Master–Detail Switcher (Scales to 50+ Groups Cleanly) */
                      <div className="grid grid-cols-[184px_1fr] h-[288px]">
                        {/* Left Column: Pinned + Scrollable Groups Rail */}
                        <div className="bg-black/20 border-r border-white/[0.07] p-2 overflow-y-auto space-y-3">
                          {/* Pinned Groups */}
                          <div className="space-y-0.5">
                            <div className="px-2 py-0.5 text-[10px] font-semibold uppercase tracking-[0.06em] text-white/35">
                              Pinned
                            </div>
                            {REPO_GROUPS.filter((g) => pinnedGroupIds.includes(g.id)).map((grp) => {
                              const count = PR_WORKSPACE_TABS.filter((t) => t.group === grp.id).length;
                              const isInspected = inspectedGroupId === grp.id;
                              return (
                                <button
                                  key={grp.id}
                                  onClick={() => setInspectedGroupId(grp.id)}
                                  className={`w-full flex items-center justify-between px-2 py-1.5 rounded-lg text-[12px] transition-colors ${
                                    isInspected
                                      ? 'bg-white/[0.11] text-white font-medium'
                                      : 'text-white/70 hover:text-white hover:bg-white/[0.05]'
                                  }`}
                                >
                                  <span className="flex items-center gap-2 min-w-0">
                                    <span className={`w-1.5 h-1.5 rounded-full shrink-0 ${grp.dot}`} />
                                    <span className="truncate">{grp.label}</span>
                                  </span>
                                  <span className="font-mono text-[10px] text-white/40">{count}</span>
                                </button>
                              );
                            })}
                          </div>

                          {/* All Other Groups */}
                          <div className="space-y-0.5">
                            <div className="px-2 py-0.5 text-[10px] font-semibold uppercase tracking-[0.06em] text-white/35">
                              All Groups ({REPO_GROUPS.length})
                            </div>
                            {REPO_GROUPS.filter((g) => !pinnedGroupIds.includes(g.id)).map((grp) => {
                              const count = PR_WORKSPACE_TABS.filter((t) => t.group === grp.id).length;
                              const isInspected = inspectedGroupId === grp.id;
                              return (
                                <button
                                  key={grp.id}
                                  onClick={() => setInspectedGroupId(grp.id)}
                                  className={`w-full flex items-center justify-between px-2 py-1.5 rounded-lg text-[12px] transition-colors ${
                                    isInspected
                                      ? 'bg-white/[0.11] text-white font-medium'
                                      : 'text-white/65 hover:text-white hover:bg-white/[0.05]'
                                  }`}
                                >
                                  <span className="flex items-center gap-2 min-w-0">
                                    <span className={`w-1.5 h-1.5 rounded-full shrink-0 ${grp.dot}`} />
                                    <span className="truncate">{grp.label}</span>
                                  </span>
                                  <span className="font-mono text-[10px] text-white/35">{count}</span>
                                </button>
                              );
                            })}
                          </div>
                        </div>

                        {/* Right Column: Repositories Inside Inspected Group */}
                        <div className="p-2 overflow-y-auto flex flex-col justify-between">
                          <div className="space-y-0.5">
                            <div className="px-2 py-1 flex items-center justify-between">
                              <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                                {inspectedGroupId}
                              </span>
                              <button
                                onClick={() => {
                                  setPinnedGroupIds((prev) =>
                                    prev.includes(inspectedGroupId)
                                      ? prev.filter((id) => id !== inspectedGroupId)
                                      : [...prev, inspectedGroupId]
                                  );
                                }}
                                title="Pin or unpin this group"
                                className={`inline-flex items-center gap-1 text-[10.5px] px-1.5 py-0.5 rounded transition-colors ${
                                  pinnedGroupIds.includes(inspectedGroupId)
                                    ? 'text-[#64B5FF] bg-[#0A84FF]/15'
                                    : 'text-white/45 hover:text-white'
                                }`}
                              >
                                <Pin className="w-2.5 h-2.5" />
                                <span>
                                  {pinnedGroupIds.includes(inspectedGroupId) ? 'Pinned' : 'Pin'}
                                </span>
                              </button>
                            </div>

                            {PR_WORKSPACE_TABS.filter((t) => t.group === inspectedGroupId).map(
                              (tab) => {
                                const isCurrent = tab.id === activeTab;
                                return (
                                  <button
                                    key={tab.id}
                                    onClick={() => {
                                      setActiveTab(tab.id);
                                      setActiveRepoGroup(tab.group);
                                      setShowWorkspaceSwitcher(false);
                                      if (tab.id === 'faith-tab') {
                                        setWorkspaceMode('prs');
                                        setSidebarView('prs');
                                      } else if (tab.id === 'kingdom-ws') {
                                        setWorkspaceMode('graph');
                                        setSidebarView('commits');
                                      } else if (tab.id === 'app') {
                                        setWorkspaceMode('diff');
                                        setSidebarView('commits');
                                      }
                                    }}
                                    className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded-lg text-[12.5px] transition-colors ${
                                      isCurrent
                                        ? 'bg-[#0A84FF] text-white font-medium'
                                        : 'text-white/80 hover:bg-white/[0.07] hover:text-white'
                                    }`}
                                  >
                                    <span className="flex items-center gap-2 min-w-0">
                                      <GitBranch
                                        className={`w-3.5 h-3.5 shrink-0 ${
                                          isCurrent ? 'text-white' : 'text-white/40'
                                        }`}
                                        strokeWidth={1.6}
                                      />
                                      <span className="truncate">{tab.name}</span>
                                    </span>
                                    <span className="flex items-center gap-1.5 shrink-0">
                                      {tab.badge && (
                                        <span
                                          className={`px-1.5 py-0 rounded-full text-[10px] font-mono ${
                                            isCurrent
                                              ? 'bg-white/20 text-white'
                                              : 'bg-white/[0.08] text-white/65'
                                          }`}
                                        >
                                          {tab.badge}
                                        </span>
                                      )}
                                      {isCurrent && (
                                        <Check className="w-3.5 h-3.5" strokeWidth={2.2} />
                                      )}
                                    </span>
                                  </button>
                                );
                              }
                            )}
                          </div>

                          <button
                            onClick={() => {
                              setShowWorkspaceSwitcher(false);
                              triggerToast(`Added repository to ${inspectedGroupId}`);
                            }}
                            className="mt-2 w-full flex items-center gap-2 px-2.5 py-1.5 rounded-lg text-[11.5px] text-white/55 hover:text-white hover:bg-white/[0.06] transition-colors border-t border-white/[0.06] pt-2"
                          >
                            <Plus className="w-3.5 h-3.5" strokeWidth={1.75} />
                            <span>Add Repo to {inspectedGroupId}…</span>
                          </button>
                        </div>
                      </div>
                    )}

                    {/* Bottom Popover Footer */}
                    <div className="px-3 py-2 bg-white/[0.02] border-t border-white/[0.07] flex items-center justify-between text-[11px]">
                      <button
                        onClick={() => {
                          setShowWorkspaceSwitcher(false);
                          triggerToast('Created new workspace group');
                        }}
                        className="inline-flex items-center gap-1 text-[#64B5FF] hover:underline font-medium"
                      >
                        <Plus className="w-3 h-3" />
                        <span>New Group…</span>
                      </button>
                      <span className="text-white/35 font-mono text-[10px]">
                        Click group to browse · Pin favorites
                      </span>
                    </div>
                  </div>
                </>
              )}
            </div>
          </div>

          {/* Right Cluster: Airy, Focused Primary Controls (Sync + Actions + ⌘K + Settings) */}
          <div className="flex items-center gap-2 shrink-0">
            {workspaceMode === 'prs' ? (
              <>
                <button
                  onClick={() => {
                    setWorkspaceMode('graph');
                    setSidebarView('commits');
                  }}
                  className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg bg-white/[0.05] hover:bg-white/[0.1] border border-white/[0.07] text-[12px] font-medium text-white/85 transition-colors"
                >
                  <ChevronLeft className="w-3.5 h-3.5 text-white/60" strokeWidth={1.8} />
                  <span>Graph</span>
                </button>

                <button
                  onClick={() => triggerToast(`Copied PR #${activePr.number} link`)}
                  title="Copy Pull Request URL"
                  className="p-1.5 rounded-lg bg-white/[0.05] hover:bg-white/[0.1] border border-white/[0.07] text-white/70 hover:text-white transition-colors"
                >
                  <Link2 className="w-3.5 h-3.5" strokeWidth={1.6} />
                </button>

                <button
                  onClick={() => triggerToast(`Opening PR #${activePr.number} on GitHub`)}
                  title="Open on GitHub"
                  className="p-1.5 rounded-lg bg-white/[0.05] hover:bg-white/[0.1] border border-white/[0.07] text-white/70 hover:text-white transition-colors"
                >
                  <ExternalLink className="w-3.5 h-3.5" strokeWidth={1.6} />
                </button>
              </>
            ) : (
              <>
                {/* Unified Sync Pill: Pull & Push */}
                <div className="flex items-center bg-white/[0.045] border border-white/[0.07] rounded-lg p-0.5">
                  <button
                    onClick={() => triggerToast('Pulling latest changes from origin…')}
                    title="Pull (⇧⌘L)"
                    className="flex items-center gap-1.5 px-2.5 py-1 rounded-md text-[12px] font-medium text-white/75 hover:text-white hover:bg-white/[0.07] transition-colors"
                  >
                    <ArrowDown className="w-3.5 h-3.5 text-white/55" strokeWidth={1.7} />
                    <span className="hidden sm:inline">Pull</span>
                  </button>
                  <div className="w-[1px] h-3.5 bg-white/[0.08]" />
                  <button
                    onClick={() => triggerToast('Pushing commits to origin…')}
                    title="Push (⌘P)"
                    className="flex items-center gap-1.5 px-2.5 py-1 rounded-md text-[12px] font-medium text-white/85 hover:text-white hover:bg-white/[0.07] transition-colors"
                  >
                    <ArrowUp className="w-3.5 h-3.5 text-[#64B5FF]" strokeWidth={1.75} />
                    <span className="hidden sm:inline">Push</span>
                  </button>
                </div>

                {/* Consolidated Actions Popover Menu (Branch, Commit, Stash, Terminal, Force Push…) */}
                <div className="relative">
                  <button
                    onClick={() => {
                      setShowActionsMenu((prev) => !prev);
                      setActiveActionSubmenu(null);
                    }}
                    className={`flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border text-[12px] font-medium transition-colors ${
                      showActionsMenu
                        ? 'bg-[#0A84FF]/18 border-[#0A84FF]/45 text-white'
                        : 'bg-white/[0.045] hover:bg-white/[0.08] border-white/[0.07] text-white/80 hover:text-white'
                    }`}
                  >
                    <span>Actions</span>
                    <ChevronDown
                      className={`w-3.5 h-3.5 text-white/45 transition-transform duration-150 ${
                        showActionsMenu ? 'rotate-180 text-white' : ''
                      }`}
                      strokeWidth={1.8}
                    />
                  </button>

                  {showActionsMenu && (
                    <>
                      <div
                        onClick={() => {
                          setShowActionsMenu(false);
                          setActiveActionSubmenu(null);
                        }}
                        className="fixed inset-0 z-40"
                      />

                      <div className="absolute right-0 top-10 w-[256px] bg-[#1C1F26]/95 backdrop-blur-2xl border border-white/[0.14] rounded-xl p-1.5 shadow-[0_24px_60px_rgba(0,0,0,0.85)] z-50 text-[12.5px] text-white/90 select-none">
                        {/* 1. Branch Actions… */}
                        <div
                          onMouseEnter={() => setActiveActionSubmenu('branch')}
                          className="relative"
                        >
                          <button
                            onClick={() =>
                              setActiveActionSubmenu((prev) => (prev === 'branch' ? null : 'branch'))
                            }
                            className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] transition-colors ${
                              activeActionSubmenu === 'branch'
                                ? 'bg-[#0A84FF] text-white'
                                : 'hover:bg-[#0A84FF] hover:text-white group'
                            }`}
                          >
                            <span className="flex items-center gap-2.5">
                              <GitBranch
                                className={`w-3.5 h-3.5 ${
                                  activeActionSubmenu === 'branch'
                                    ? 'text-white'
                                    : 'text-white/55 group-hover:text-white'
                                }`}
                                strokeWidth={1.6}
                              />
                              <span>Branch Actions…</span>
                            </span>
                            <ChevronRight className="w-3.5 h-3.5 opacity-75" strokeWidth={1.8} />
                          </button>

                          {activeActionSubmenu === 'branch' && (
                            <div className="absolute right-[calc(100%+6px)] top-0 w-[224px] bg-[#1C1F26]/95 backdrop-blur-2xl border border-white/[0.14] rounded-xl p-1.5 shadow-[0_24px_60px_rgba(0,0,0,0.85)] space-y-0.5">
                              {[
                                { label: 'New Branch from HEAD…', shortcut: '⌘B' },
                                { label: 'Merge Branch into HEAD…', shortcut: '' },
                                { label: 'Rebase onto origin/main…', shortcut: '' },
                                { label: 'Prune Merged Local Branches', shortcut: '' },
                              ].map((sub) => (
                                <button
                                  key={sub.label}
                                  onClick={() => {
                                    setShowActionsMenu(false);
                                    setActiveActionSubmenu(null);
                                    triggerToast(sub.label.replace('…', ''));
                                  }}
                                  className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] text-[12px] text-white/85 hover:bg-[#0A84FF] hover:text-white transition-colors group"
                                >
                                  <span>{sub.label}</span>
                                  {sub.shortcut && (
                                    <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                                      {sub.shortcut}
                                    </kbd>
                                  )}
                                </button>
                              ))}
                            </div>
                          )}
                        </div>

                        {/* 2. Commit & Stash Actions… */}
                        <div
                          onMouseEnter={() => setActiveActionSubmenu('commit')}
                          className="relative"
                        >
                          <button
                            onClick={() =>
                              setActiveActionSubmenu((prev) => (prev === 'commit' ? null : 'commit'))
                            }
                            className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] transition-colors ${
                              activeActionSubmenu === 'commit'
                                ? 'bg-[#0A84FF] text-white'
                                : 'hover:bg-[#0A84FF] hover:text-white group'
                            }`}
                          >
                            <span className="flex items-center gap-2.5">
                              <GitCommit
                                className={`w-3.5 h-3.5 ${
                                  activeActionSubmenu === 'commit'
                                    ? 'text-white'
                                    : 'text-white/55 group-hover:text-white'
                                }`}
                                strokeWidth={1.6}
                              />
                              <span>Commit & Stash…</span>
                            </span>
                            <ChevronRight className="w-3.5 h-3.5 opacity-75" strokeWidth={1.8} />
                          </button>

                          {activeActionSubmenu === 'commit' && (
                            <div className="absolute right-[calc(100%+6px)] top-0 w-[224px] bg-[#1C1F26]/95 backdrop-blur-2xl border border-white/[0.14] rounded-xl p-1.5 shadow-[0_24px_60px_rgba(0,0,0,0.85)] space-y-0.5">
                              {[
                                { label: 'Amend Last Commit…', shortcut: '⌘E' },
                                { label: 'Stash Working Changes', shortcut: '⌥⌘S' },
                                { label: 'Undo Last Local Commit', shortcut: '⌘Z' },
                                { label: 'Copy Commit SHA', shortcut: '⇧⌘C' },
                              ].map((sub) => (
                                <button
                                  key={sub.label}
                                  onClick={() => {
                                    setShowActionsMenu(false);
                                    setActiveActionSubmenu(null);
                                    if (sub.label.includes('Amend')) {
                                      setWorkspaceMode('graph');
                                      setSelectedSha('83289c2');
                                      setDraftMessage(headMessage);
                                      setIsEditingMessage(true);
                                    } else {
                                      triggerToast(sub.label.replace('…', ''));
                                    }
                                  }}
                                  className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] text-[12px] text-white/85 hover:bg-[#0A84FF] hover:text-white transition-colors group"
                                >
                                  <span>{sub.label}</span>
                                  {sub.shortcut && (
                                    <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                                      {sub.shortcut}
                                    </kbd>
                                  )}
                                </button>
                              ))}
                            </div>
                          )}
                        </div>

                        <div className="my-1 h-[1px] bg-white/[0.08] mx-1.5" />

                        {/* 3. Force Push with Lease… */}
                        <button
                          onMouseEnter={() => setActiveActionSubmenu(null)}
                          onClick={() => {
                            setShowActionsMenu(false);
                            setActiveActionSheet('force-push');
                          }}
                          className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] text-amber-300/95 hover:bg-amber-500/20 hover:text-amber-200 transition-colors group"
                        >
                          <span className="flex items-center gap-2.5">
                            <ShieldAlert className="w-3.5 h-3.5 text-amber-400" strokeWidth={1.6} />
                            <span>Force Push with Lease…</span>
                          </span>
                          <kbd className="font-mono text-[10.5px] text-white/40 group-hover:text-amber-200/80">
                            ⇧⌘P
                          </kbd>
                        </button>

                        {/* 4. Delete Remote Tag… */}
                        <button
                          onMouseEnter={() => setActiveActionSubmenu(null)}
                          onClick={() => {
                            setShowActionsMenu(false);
                            setActiveActionSheet('delete-tag');
                          }}
                          className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] text-rose-300/95 hover:bg-rose-500/20 hover:text-rose-200 transition-colors"
                        >
                          <span className="flex items-center gap-2.5">
                            <Tag className="w-3.5 h-3.5 text-rose-400" strokeWidth={1.6} />
                            <span>Delete Remote Tag…</span>
                          </span>
                        </button>

                        <div className="my-1 h-[1px] bg-white/[0.08] mx-1.5" />

                        {/* 5. Fetch All Remotes */}
                        <button
                          onMouseEnter={() => setActiveActionSubmenu(null)}
                          onClick={() => {
                            setShowActionsMenu(false);
                            triggerToast('Fetched all remotes · Up to date');
                          }}
                          className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] hover:bg-[#0A84FF] hover:text-white transition-colors group"
                        >
                          <span className="flex items-center gap-2.5">
                            <RefreshCw
                              className="w-3.5 h-3.5 text-white/55 group-hover:text-white"
                              strokeWidth={1.6}
                            />
                            <span>Fetch All Remotes</span>
                          </span>
                          <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                            ⇧⌘F
                          </kbd>
                        </button>

                        {/* 6. Open in Terminal */}
                        <button
                          onMouseEnter={() => setActiveActionSubmenu(null)}
                          onClick={() => {
                            setShowActionsMenu(false);
                            triggerToast('Opened Terminal in workspace');
                          }}
                          className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] hover:bg-[#0A84FF] hover:text-white transition-colors group"
                        >
                          <span className="flex items-center gap-2.5">
                            <Terminal
                              className="w-3.5 h-3.5 text-white/55 group-hover:text-white"
                              strokeWidth={1.6}
                            />
                            <span>Open in Terminal</span>
                          </span>
                          <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                            ⌘T
                          </kbd>
                        </button>

                        {/* 7. Reveal in Finder */}
                        <button
                          onMouseEnter={() => setActiveActionSubmenu(null)}
                          onClick={() => {
                            setShowActionsMenu(false);
                            const path =
                              workspaceMode === 'diff'
                                ? '/Users/drewatkison/Documents/angular-structure-app'
                                : '/Users/drewatkison/Documents/kingdom-flow-workspace';
                            triggerToast(`Revealed in Finder: ${path}`);
                          }}
                          className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-[7px] hover:bg-[#0A84FF] hover:text-white transition-colors group"
                        >
                          <span className="flex items-center gap-2.5">
                            <FolderSearch
                              className="w-3.5 h-3.5 text-white/55 group-hover:text-white"
                              strokeWidth={1.6}
                            />
                            <span>Reveal in Finder</span>
                          </span>
                          <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                            ⌥⌘R
                          </kbd>
                        </button>
                      </div>
                    </>
                  )}
                </div>
              </>
            )}

            {/* Compact Spotlight Command Trigger (⌘K) */}
            <button
              onClick={() => setShowCommandPalette(true)}
              title="Command Palette (⌘K)"
              className="flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg bg-white/[0.045] hover:bg-white/[0.09] border border-white/[0.07] text-[11.5px] text-white/65 hover:text-white transition-colors"
            >
              <Search className="w-3.5 h-3.5 text-white/50" strokeWidth={1.6} />
              <kbd className="font-mono text-[10.5px] text-white/65">⌘K</kbd>
            </button>

            {/* Native macOS Settings Button (⌘,) */}
            <button
              onClick={() => setShowSettingsWindow(true)}
              title="Settings (⌘,)"
              className={`p-1.5 rounded-lg border transition-colors ${
                showSettingsWindow
                  ? 'bg-white/[0.12] border-white/[0.15] text-white'
                  : 'bg-white/[0.045] hover:bg-white/[0.09] border-white/[0.07] text-white/65 hover:text-white'
              }`}
            >
              <Settings className="w-3.5 h-3.5" strokeWidth={1.6} />
            </button>
          </div>
        </header>

        {/* ===================================================================
            2. MAIN WORKSPACE CONTENT (COMMIT FILE DIFF vs PULL REQUESTS vs GRAPH)
        =================================================================== */}
        {workspaceMode === 'diff' ? (
          <div className="flex-1 flex min-h-0 overflow-hidden relative">
            {/* ---------------------------------------------------------------
                LEFT PANE: CALM macOS FINDER / XCODE SOURCE CONTROL NAVIGATOR
            --------------------------------------------------------------- */}
            {!sidebarCollapsed && renderCalmSourceList('diff')}

            {/* ---------------------------------------------------------------
                CENTER PANE: SIDE-BY-SIDE COMMIT FILE DIFF INSPECTOR
            --------------------------------------------------------------- */}
            <main className="flex-1 bg-[#101216] flex flex-col min-w-0">
              {/* Translucent File Sub-Header Bar (40px) */}
              <div className="h-10 bg-white/[0.025] border-b border-white/[0.06] px-3.5 flex items-center justify-between gap-3 shrink-0">
                <div className="flex items-center gap-2.5 min-w-0">
                  <button
                    onClick={() => {
                      setWorkspaceMode('graph');
                      setSidebarView('commits');
                    }}
                    title="Back to commit history"
                    className="inline-flex items-center gap-1 px-2 py-1 rounded-lg bg-white/[0.05] hover:bg-white/[0.1] border border-white/[0.07] text-[11.5px] font-medium text-white/80 hover:text-white transition-colors shrink-0"
                  >
                    <ChevronLeft className="w-3.5 h-3.5 text-white/60" strokeWidth={1.8} />
                    <span className="hidden sm:inline">Commits</span>
                  </button>

                  <FileCode className="w-3.5 h-3.5 text-sky-400 shrink-0" strokeWidth={1.6} />

                  <div className="font-mono text-[12px] truncate" title={activeCommitDiffFile.path}>
                    <span className="text-white/40">{activeCommitDiffFile.dir}</span>
                    <span className="text-white font-semibold">{activeCommitDiffFile.name}</span>
                  </div>
                </div>

                {/* Right Diff Controls: NSSegmentedControl (Split | Unified) + Wrap */}
                <div className="flex items-center gap-2 shrink-0">
                  <div className="flex items-center bg-black/35 p-0.5 rounded-lg border border-white/[0.07]">
                    <button
                      onClick={() => setCommitDiffMode('split')}
                      className={`flex items-center gap-1 px-2 py-0.5 rounded-md text-[11px] font-medium transition-colors ${
                        commitDiffMode === 'split'
                          ? 'bg-white/[0.13] text-white shadow-xs'
                          : 'text-white/50 hover:text-white/80'
                      }`}
                    >
                      <Columns2 className="w-3 h-3" />
                      <span>Split</span>
                    </button>
                    <button
                      onClick={() => setCommitDiffMode('unified')}
                      className={`flex items-center gap-1 px-2 py-0.5 rounded-md text-[11px] font-medium transition-colors ${
                        commitDiffMode === 'unified'
                          ? 'bg-white/[0.13] text-white shadow-xs'
                          : 'text-white/50 hover:text-white/80'
                      }`}
                    >
                      <Rows3 className="w-3 h-3" />
                      <span>Unified</span>
                    </button>
                  </div>

                  <button
                    onClick={() => setCommitDiffWrap((prev) => !prev)}
                    title="Toggle line wrap"
                    className={`p-1.5 rounded-lg border transition-colors ${
                      commitDiffWrap
                        ? 'bg-white/[0.12] border-white/[0.15] text-white'
                        : 'bg-white/[0.04] border-white/[0.07] text-white/55 hover:text-white'
                    }`}
                  >
                    <WrapText className="w-3.5 h-3.5" />
                  </button>

                  <button
                    onClick={() => triggerToast(`Copied ${activeCommitDiffFile.path}`)}
                    title="Copy file path"
                    className="p-1.5 rounded-lg bg-white/[0.04] hover:bg-white/[0.09] border border-white/[0.07] text-white/55 hover:text-white transition-colors"
                  >
                    <Copy className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>

              {/* Dual-Pane Parent vs Commit Header Bar */}
              {commitDiffMode === 'split' ? (
                <div className="grid grid-cols-2 bg-[#13151B] border-b border-white/[0.06] text-[11.5px] font-mono shrink-0">
                  <div className="px-4 py-1.5 border-r border-white/[0.06] flex items-center justify-between text-white/65">
                    <span>Parent {COMMIT_37108C6.parentSha}</span>
                    <span className="text-[10.5px] text-white/35">Before</span>
                  </div>
                  <div className="px-4 py-1.5 flex items-center justify-between text-white/90">
                    <span>Commit {COMMIT_37108C6.sha}</span>
                    <span className="text-[10.5px] text-emerald-400">
                      +{activeCommitDiffFile.additions} lines
                    </span>
                  </div>
                </div>
              ) : (
                <div className="px-4 py-1.5 bg-[#13151B] border-b border-white/[0.06] text-[11.5px] font-mono text-white/75 flex items-center justify-between shrink-0">
                  <span>
                    {COMMIT_37108C6.parentSha} → {COMMIT_37108C6.sha}
                  </span>
                  <span className="text-[10.5px] text-emerald-400">
                    +{activeCommitDiffFile.additions} lines
                  </span>
                </div>
              )}

              {/* Hunk Header Banner */}
              <div className="px-4 py-1.5 bg-sky-500/[0.06] border-b border-white/[0.06] font-mono text-[11.5px] text-sky-300/95 flex items-center justify-between shrink-0">
                <span className="truncate">{activeCommitDiffFile.hunkHeader}</span>
                <button
                  onClick={() => triggerToast('Copied diff hunk')}
                  className="text-[10.5px] text-white/45 hover:text-white transition-colors shrink-0 ml-2"
                >
                  Copy hunk
                </button>
              </div>

              {/* Code Diff Rows */}
              <div className="flex-1 overflow-auto font-mono text-[12.5px] leading-[1.65] bg-[#0D0F13]">
                {commitDiffMode === 'split' ? (
                  <div className="divide-y divide-white/[0.02]">
                    {activeCommitDiffFile.splitRows.map((row, idx) => {
                      const isAdded = row.type === 'add';
                      const isModified = row.type === 'modify';

                      return (
                        <div key={idx} className="grid grid-cols-2 min-w-0">
                          {/* LEFT PANE: Parent 80b87fd */}
                          <div
                            className={`grid grid-cols-[44px_1fr] border-r border-white/[0.06] min-w-0 ${
                              isAdded
                                ? 'bg-[#14171D]/65'
                                : isModified
                                ? 'bg-rose-500/[0.08]'
                                : 'hover:bg-white/[0.02]'
                            }`}
                          >
                            <span className="py-0.5 pr-2.5 text-right text-white/30 select-none">
                              {row.leftNum ?? ''}
                            </span>
                            <pre
                              className={`py-0.5 px-3 min-w-0 ${
                                commitDiffWrap ? 'whitespace-pre-wrap break-all' : 'whitespace-pre overflow-x-auto'
                              } ${isModified ? 'text-rose-200' : 'text-white/80'}`}
                            >
                              {isAdded ? ' ' : highlightTsLine(row.leftCode)}
                            </pre>
                          </div>

                          {/* RIGHT PANE: Commit 37108c6 */}
                          <div
                            className={`grid grid-cols-[44px_20px_1fr] min-w-0 ${
                              isAdded || isModified
                                ? 'bg-[#30D158]/[0.10] hover:bg-[#30D158]/[0.15]'
                                : 'hover:bg-white/[0.02]'
                            }`}
                          >
                            <span
                              className={`py-0.5 pr-2 text-right select-none ${
                                isAdded || isModified ? 'text-[#30D158]/85' : 'text-white/30'
                              }`}
                            >
                              {row.rightNum ?? ''}
                            </span>
                            <span
                              className={`py-0.5 text-center font-bold select-none ${
                                isAdded || isModified ? 'text-[#30D158]' : 'text-transparent'
                              }`}
                            >
                              +
                            </span>
                            <pre
                              className={`py-0.5 pr-3 min-w-0 ${
                                commitDiffWrap ? 'whitespace-pre-wrap break-all' : 'whitespace-pre overflow-x-auto'
                              } ${isAdded || isModified ? 'text-emerald-100' : 'text-white/80'}`}
                            >
                              {highlightTsLine(row.rightCode)}
                            </pre>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  /* Unified Diff Mode */
                  <div className="divide-y divide-white/[0.02]">
                    {activeCommitDiffFile.splitRows.map((row, idx) => {
                      const isAdded = row.type === 'add' || row.type === 'modify';
                      return (
                        <div
                          key={idx}
                          className={`grid grid-cols-[44px_44px_24px_1fr] ${
                            isAdded ? 'bg-[#30D158]/[0.10]' : 'hover:bg-white/[0.02]'
                          }`}
                        >
                          <span className="py-0.5 pr-2 text-right text-white/30 select-none">
                            {row.leftNum ?? ''}
                          </span>
                          <span
                            className={`py-0.5 pr-2 text-right select-none border-r border-white/[0.06] ${
                              isAdded ? 'text-[#30D158]/85' : 'text-white/30'
                            }`}
                          >
                            {row.rightNum ?? ''}
                          </span>
                          <span
                            className={`py-0.5 text-center font-bold select-none ${
                              isAdded ? 'text-[#30D158]' : 'text-transparent'
                            }`}
                          >
                            +
                          </span>
                          <pre
                            className={`py-0.5 px-3 ${
                              commitDiffWrap ? 'whitespace-pre-wrap break-all' : 'whitespace-pre overflow-x-auto'
                            } ${isAdded ? 'text-emerald-100' : 'text-white/80'}`}
                          >
                            {highlightTsLine(row.rightCode)}
                          </pre>
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            </main>

            {/* ---------------------------------------------------------------
                RIGHT PANE: CALM macOS XCODE / NOTES-STYLE INSPECTOR (316px)
            --------------------------------------------------------------- */}
            <aside className="w-[316px] bg-[#14161C]/90 backdrop-blur-2xl border-l border-white/[0.06] flex flex-col shrink-0">
              {/* Top Inspector Switcher: Native NSSegmentedControl (Commit | Files) */}
              <div className="p-3 border-b border-white/[0.05]">
                <div className="grid grid-cols-2 bg-black/35 p-0.5 rounded-[7px] border border-white/[0.06]">
                  <button
                    onClick={() => setRightInspectorTab('details')}
                    className={`py-1 rounded-[5px] text-[11.5px] font-medium transition-all duration-150 ${
                      rightInspectorTab === 'details'
                        ? 'bg-white/[0.12] text-white shadow-[0_1px_2px_rgba(0,0,0,0.35)]'
                        : 'text-white/50 hover:text-white/80'
                    }`}
                  >
                    Commit
                  </button>
                  <button
                    onClick={() => setRightInspectorTab('files')}
                    className={`py-1 rounded-[5px] text-[11.5px] font-medium flex items-center justify-center gap-1.5 transition-all duration-150 ${
                      rightInspectorTab === 'files'
                        ? 'bg-white/[0.12] text-white shadow-[0_1px_2px_rgba(0,0,0,0.35)]'
                        : 'text-white/50 hover:text-white/80'
                    }`}
                  >
                    <span>Files</span>
                    <span className="px-1.5 py-0 rounded-full text-[10px] font-mono bg-white/[0.08] text-white/75">
                      {COMMIT_37108C6.files.length}
                    </span>
                  </button>
                </div>
              </div>

              {rightInspectorTab === 'details' ? (
                <div className="flex-1 overflow-y-auto p-4 space-y-5">
                  {/* Commit Headline & Clean Metadata */}
                  <div className="space-y-2.5">
                    <div className="flex items-center justify-between">
                      <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                        Merge Commit
                      </span>
                      <button
                        onClick={() => triggerToast(`Copied SHA ${COMMIT_37108C6.sha}`)}
                        title="Copy SHA"
                        className="inline-flex items-center gap-1 px-2 py-0.5 rounded-[6px] bg-white/[0.05] hover:bg-white/[0.1] font-mono text-[11px] text-white/80 transition-colors"
                      >
                        <span>{COMMIT_37108C6.sha}</span>
                        <Copy className="w-2.5 h-2.5 text-white/45" strokeWidth={1.6} />
                      </button>
                    </div>

                    <h2 className="text-[14.5px] font-semibold text-white tracking-tight leading-snug break-words">
                      {COMMIT_37108C6.title}
                    </h2>

                    <p className="text-[12.5px] text-white/60 leading-relaxed">
                      {COMMIT_37108C6.body}
                    </p>

                    <div className="flex items-center gap-2 pt-1 text-[11.5px] text-white/50">
                      <div className="w-4 h-4 rounded-full bg-white/[0.12] text-[8.5px] font-semibold text-white flex items-center justify-center shrink-0">
                        DA
                      </div>
                      <span className="text-white/80 font-medium">{COMMIT_37108C6.author}</span>
                      <span>·</span>
                      <span>{COMMIT_37108C6.dateFull}</span>
                    </div>
                  </div>

                  <div className="h-[1px] bg-white/[0.05]" />

                  {/* Quiet Apple System-Settings Grouped Card */}
                  <div className="space-y-2">
                    <div className="flex items-center justify-between px-0.5">
                      <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                        Worktree & Branch
                      </span>
                      <button
                        onClick={() => setShowRefsPopover((prev) => !prev)}
                        className="text-[11px] font-mono text-white/45 hover:text-white/80 transition-colors"
                      >
                        2 refs {showRefsPopover ? '▴' : '▾'}
                      </button>
                    </div>

                    <div className="p-3 rounded-xl bg-white/[0.03] border border-white/[0.06] space-y-2.5">
                      <div className="flex items-center justify-between gap-2">
                        <div className="flex items-center gap-2 min-w-0">
                          <span className="w-2 h-2 rounded-full bg-emerald-400 shrink-0" />
                          <span className="font-mono text-[12.5px] font-medium text-white truncate">
                            release
                          </span>
                        </div>
                        <button
                          onClick={() => triggerToast('Merge into release dialog')}
                          className="px-2.5 py-1 rounded-[7px] bg-white/[0.07] hover:bg-white/[0.12] text-white/85 hover:text-white text-[11.5px] font-medium transition-colors shrink-0"
                        >
                          Merge…
                        </button>
                      </div>

                      {showRefsPopover && (
                        <div className="pt-2 border-t border-white/[0.05] space-y-1 font-mono text-[11px] text-white/60">
                          <div className="flex items-center justify-between">
                            <span>local/release</span>
                            <span className="text-emerald-400">HEAD</span>
                          </div>
                          <div className="flex items-center justify-between">
                            <span>origin/release</span>
                            <span className="text-white/40">synced</span>
                          </div>
                        </div>
                      )}

                      <div className="text-[11.5px] text-white/45 leading-snug">
                        Checked out in this worktree · Up to date with origin
                      </div>
                    </div>
                  </div>

                  {/* Calm Key-Value Parents Section */}
                  <div className="space-y-2">
                    <button
                      onClick={() => setShowMergeParents((prev) => !prev)}
                      className="w-full flex items-center justify-between px-0.5 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40 hover:text-white/65 transition-colors"
                    >
                      <span>Parents</span>
                      <span className="font-mono font-normal">
                        2 commits {showMergeParents ? '▴' : '▾'}
                      </span>
                    </button>

                    <div className="rounded-xl bg-white/[0.025] border border-white/[0.05] divide-y divide-white/[0.05] font-mono text-[11.5px]">
                      <div className="px-3 py-2 flex items-center justify-between text-white/75">
                        <span>80b87fd</span>
                        <span className="font-sans text-[11px] text-white/40">Base</span>
                      </div>
                      {showMergeParents && (
                        <div className="px-3 py-2 flex items-center justify-between text-white/75">
                          <span>4c91e2a</span>
                          <span className="font-sans text-[11px] text-white/40">PR #108</span>
                        </div>
                      )}
                    </div>
                  </div>

                  {/* Quick Jump to Changed Files */}
                  <div className="space-y-2">
                    <div className="flex items-center justify-between px-0.5">
                      <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                        Modified Files
                      </span>
                      <button
                        onClick={() => setRightInspectorTab('files')}
                        className="text-[11px] text-[#64B5FF] hover:underline"
                      >
                        View all
                      </button>
                    </div>

                    <div className="space-y-1">
                      {COMMIT_37108C6.files.map((file) => {
                        const isSelected = file.id === activeCommitDiffFile.id;
                        return (
                          <button
                            key={file.id}
                            onClick={() => setSelectedDiffFileId(file.id)}
                            className={`w-full flex items-center justify-between gap-2 px-2.5 py-2 rounded-lg text-left transition-colors ${
                              isSelected
                                ? 'bg-[#0A84FF]/15 text-[#64B5FF]'
                                : 'text-white/75 hover:bg-white/[0.05] hover:text-white'
                            }`}
                          >
                            <span className="font-mono text-[11.5px] truncate">{file.name}</span>
                            <span className="font-mono text-[10.5px] text-white/40 shrink-0">
                              +{file.additions}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  </div>
                </div>
              ) : (
                /* FILES TAB IN INSPECTOR */
                <div className="flex-1 flex flex-col min-h-0">
                  <div className="px-3.5 py-2.5 border-b border-white/[0.05] flex items-center justify-between">
                    <span className="text-[11.5px] text-white/55">2 modified files</span>
                    <div className="flex items-center bg-black/35 p-0.5 rounded-[6px] border border-white/[0.06]">
                      <button
                        onClick={() => setCommitDiffFileView('path')}
                        className={`px-2 py-0.5 rounded-[4px] text-[10.5px] font-medium transition-colors ${
                          commitDiffFileView === 'path'
                            ? 'bg-white/[0.12] text-white'
                            : 'text-white/50 hover:text-white/80'
                        }`}
                      >
                        Path
                      </button>
                      <button
                        onClick={() => setCommitDiffFileView('tree')}
                        className={`px-2 py-0.5 rounded-[4px] text-[10.5px] font-medium transition-colors ${
                          commitDiffFileView === 'tree'
                            ? 'bg-white/[0.12] text-white'
                            : 'text-white/50 hover:text-white/80'
                        }`}
                      >
                        Tree
                      </button>
                    </div>
                  </div>

                  <div className="flex-1 overflow-y-auto p-2.5 space-y-1">
                    {commitDiffFileView === 'path' ? (
                      COMMIT_37108C6.files.map((file) => {
                        const isSelected = file.id === activeCommitDiffFile.id;
                        return (
                          <button
                            key={file.id}
                            onClick={() => setSelectedDiffFileId(file.id)}
                            title={file.path}
                            className={`w-full flex items-center justify-between gap-2 px-3 py-2 rounded-lg text-left transition-colors ${
                              isSelected
                                ? 'bg-[#0A84FF]/16 text-[#64B5FF]'
                                : 'hover:bg-white/[0.05] text-white/80'
                            }`}
                          >
                            <div className="min-w-0">
                              <div className="font-mono text-[12px] font-medium truncate">
                                {file.name}
                              </div>
                              <div className="font-mono text-[10.5px] text-white/35 truncate">
                                {file.dir}
                              </div>
                            </div>
                            <span className="font-mono text-[10.5px] text-amber-400/90 shrink-0">
                              M
                            </span>
                          </button>
                        );
                      })
                    ) : (
                      <div className="p-1.5 space-y-1">
                        <div className="flex items-center gap-1.5 px-2 py-1 text-[11px] font-mono text-white/55">
                          <ChevronDown className="w-3 h-3 text-white/40" />
                          <FolderOpen className="w-3.5 h-3.5 text-white/45" />
                          <span className="truncate">src/app/shared/components/custom-select</span>
                        </div>
                        <div className="pl-5 space-y-0.5">
                          {COMMIT_37108C6.files.map((file) => {
                            const isSelected = file.id === activeCommitDiffFile.id;
                            return (
                              <button
                                key={file.id}
                                onClick={() => setSelectedDiffFileId(file.id)}
                                className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg text-left ${
                                  isSelected
                                    ? 'bg-[#0A84FF]/16 text-[#64B5FF]'
                                    : 'text-white/75 hover:bg-white/[0.05]'
                                }`}
                              >
                                <span className="font-mono text-[11.5px] truncate">{file.name}</span>
                                <span className="text-[10px] font-mono text-amber-400">M</span>
                              </button>
                            );
                          })}
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </aside>
          </div>
        ) : workspaceMode === 'prs' ? (
          <div className="flex-1 flex min-h-0 overflow-hidden relative">
            {/* ---------------------------------------------------------------
                LEFT PANE: CALM macOS PR SOURCE LIST (240px — MATCHING SIDEBAR)
            --------------------------------------------------------------- */}
            {!sidebarCollapsed && (
              <aside className="w-[240px] bg-[#16181D]/90 backdrop-blur-2xl border-r border-white/[0.06] flex flex-col shrink-0">
                {/* Top Controls: Apple Search Field + Unified NSSegmentedControl */}
                <div className="p-2.5 space-y-2 border-b border-white/[0.05]">
                  <div className="relative flex items-center">
                    <Search
                      className="w-3.5 h-3.5 text-white/35 absolute left-2.5 pointer-events-none"
                      strokeWidth={1.6}
                    />
                    <input
                      type="text"
                      value={prSearch}
                      onChange={(e) => setPrSearch(e.target.value)}
                      placeholder="Filter pull requests…"
                      className="w-full bg-black/25 border border-white/[0.06] focus:border-[#0A84FF]/60 rounded-[7px] pl-8 pr-8 py-1 text-[12px] text-white placeholder-white/35 focus:outline-none transition-colors duration-150"
                    />
                    {prSearch ? (
                      <button
                        onClick={() => setPrSearch('')}
                        className="absolute right-2 text-white/40 hover:text-white transition-colors"
                      >
                        <X className="w-3 h-3" />
                      </button>
                    ) : (
                      <kbd className="absolute right-2 font-mono text-[9.5px] text-white/35 pointer-events-none">
                        ⌘F
                      </kbd>
                    )}
                  </div>

                  {/* Primary Navigation NSSegmentedControl (Commits | Pull Requests) */}
                  <div className="grid grid-cols-2 bg-black/35 p-0.5 rounded-[7px] border border-white/[0.06]">
                    <button
                      onClick={() => {
                        setSidebarView('commits');
                        setWorkspaceMode('diff');
                      }}
                      className="py-1 rounded-[5px] text-[11.5px] font-medium text-white/50 hover:text-white/80 transition-all duration-150"
                    >
                      Commits
                    </button>
                    <button
                      onClick={() => {
                        setSidebarView('prs');
                        setWorkspaceMode('prs');
                      }}
                      className="py-1 rounded-[5px] text-[11.5px] font-medium flex items-center justify-center gap-1.5 bg-white/[0.12] text-white shadow-[0_1px_2px_rgba(0,0,0,0.35)] transition-all duration-150"
                    >
                      <span>Pull Requests</span>
                      <span className="px-1.5 py-0 rounded-full text-[10px] font-mono bg-white/[0.08] text-white/75">
                        4
                      </span>
                    </button>
                  </div>
                </div>

                {/* Calm Section Filter Bar (Open | Closed + New) */}
                <div className="px-2.5 pt-2.5 pb-1.5 flex items-center justify-between gap-1.5">
                  <div className="grid grid-cols-2 flex-1 bg-black/25 p-0.5 rounded-[6px] border border-white/[0.05]">
                    <button
                      onClick={() => setPrStateFilter('open')}
                      className={`py-0.5 rounded-[4px] text-[11px] font-medium transition-colors ${
                        prStateFilter === 'open'
                          ? 'bg-white/[0.1] text-white'
                          : 'text-white/45 hover:text-white/75'
                      }`}
                    >
                      Open · 4
                    </button>
                    <button
                      onClick={() => setPrStateFilter('closed')}
                      className={`py-0.5 rounded-[4px] text-[11px] font-medium transition-colors ${
                        prStateFilter === 'closed'
                          ? 'bg-white/[0.1] text-white'
                          : 'text-white/45 hover:text-white/75'
                      }`}
                    >
                      Closed · 1
                    </button>
                  </div>

                  <button
                    onClick={() => triggerToast('New Pull Request sheet')}
                    title="New Pull Request"
                    className="p-1.5 rounded-[6px] bg-white/[0.06] hover:bg-white/[0.12] text-white/80 hover:text-white transition-colors"
                  >
                    <Plus className="w-3.5 h-3.5" strokeWidth={1.75} />
                  </button>
                </div>

                {/* Calm Section Label */}
                <div className="px-3.5 pt-2 pb-1 flex items-center justify-between text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                  <span>{prReviewFilter}</span>
                  <button
                    onClick={() =>
                      setPrReviewFilter((prev) =>
                        prev === 'My review' ? 'All open' : 'My review'
                      )
                    }
                    className="normal-case font-normal text-[11px] text-white/45 hover:text-white/80 transition-colors"
                  >
                    Switch
                  </button>
                </div>

                {/* Quiet Apple Mail / Notes-Style PR Rows */}
                <div className="flex-1 overflow-y-auto px-2 pb-2 space-y-0.5">
                  {filteredPrs.map((pr) => {
                    const isSelected = pr.number === activePr.number;
                    return (
                      <button
                        key={pr.number}
                        onClick={() => {
                          setSelectedPrNumber(pr.number);
                          setSelectedPrFileId(pr.files[0]?.id || 'f1');
                          setActiveCommentLine(null);
                        }}
                        className={`w-full text-left px-2.5 py-2 rounded-[7px] transition-all duration-150 space-y-1 ${
                          isSelected
                            ? 'bg-white/[0.09] text-white'
                            : 'hover:bg-white/[0.045] text-white/75'
                        }`}
                      >
                        <div className="flex items-start justify-between gap-2">
                          <div className="flex items-start gap-2 min-w-0">
                            <span
                              className={`w-1.5 h-1.5 rounded-full mt-1.5 shrink-0 ${
                                pr.unread ? 'bg-[#0A84FF]' : 'bg-transparent'
                              }`}
                            />
                            <span
                              className={`text-[12.5px] leading-snug line-clamp-2 ${
                                isSelected ? 'text-white font-medium' : 'text-white/80'
                              }`}
                            >
                              {pr.title}
                            </span>
                          </div>
                          <span className="font-mono text-[10.5px] text-white/35 shrink-0">
                            #{pr.number}
                          </span>
                        </div>

                        <div className="flex items-center justify-between pl-3.5 text-[11px] text-white/45">
                          <span className="truncate">
                            {pr.author}
                            {pr.draft ? ' · Draft' : ''}
                          </span>
                          <span className="font-mono text-[10.5px] text-white/35 tabular-nums shrink-0">
                            {pr.updatedAt.replace(', 2026', '').replace(', 2025', '')}
                          </span>
                        </div>
                      </button>
                    );
                  })}
                </div>

                {/* Minimalist Single-Line Repository Footer */}
                <button
                  onClick={() => triggerToast('Copied /Users/drewatkison/Documents/faith-flow-ui')}
                  className="px-3 py-2.5 border-t border-white/[0.06] bg-black/15 hover:bg-white/[0.04] flex items-center justify-between gap-2 text-left transition-colors duration-150 group"
                >
                  <span className="flex items-center gap-2 min-w-0">
                    <Folder className="w-3.5 h-3.5 text-white/40 group-hover:text-white/70 shrink-0" strokeWidth={1.6} />
                    <span className="text-[11.5px] font-medium text-white/75 group-hover:text-white truncate">
                      faith-flow-ui
                    </span>
                  </span>
                  <span className="text-[10.5px] text-white/40 shrink-0">4 open</span>
                </button>
              </aside>
            )}

            {/* ---------------------------------------------------------------
                CENTER PANE: CALM PR HEADER + DIFF / CONVERSATION WORKSPACE
            --------------------------------------------------------------- */}
            <main className="flex-1 bg-[#101216] flex flex-col min-w-0">
              {/* Calm PR Detail Header */}
              <div className="px-5 pt-3.5 pb-0 border-b border-white/[0.06] bg-[#12141A] space-y-2.5 shrink-0">
                <div className="flex items-center justify-between gap-3 flex-wrap">
                  <div className="flex items-center gap-2 text-[11.5px] text-white/50 flex-wrap">
                    <span className="inline-flex items-center gap-1.5 text-emerald-400 font-medium">
                      <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                      <span>{activePr.state === 'open' ? 'Open' : 'Closed'}</span>
                    </span>
                    <span className="font-mono text-white/40">#{activePr.number}</span>
                    <span>·</span>
                    <span className="text-white/80 font-medium">{activePr.author}</span>
                    <span>opened {activePr.openedAt}</span>
                    <span>·</span>
                    <button
                      onClick={() => triggerToast(`Copied branch ${activePr.sourceBranch}`)}
                      className="font-mono text-[11px] text-white/60 hover:text-white transition-colors truncate max-w-[320px]"
                    >
                      {activePr.sourceBranch.replace('Jdrew001:', '')} →{' '}
                      {activePr.targetBranch.replace('Jdrew001:', '')}
                    </button>
                  </div>
                </div>

                <h1 className="text-[17px] font-semibold text-[#F5F5F7] tracking-[-0.015em] leading-snug">
                  {activePr.title}
                </h1>

                {/* Quiet Underline Tabs + Native macOS Submit Review Pill */}
                <div className="flex items-center justify-between gap-4 pt-0.5">
                  <div className="flex items-center gap-5">
                    <button
                      onClick={() => setPrSubTab('conversation')}
                      className={`pb-2.5 flex items-center gap-1.5 text-[12.5px] font-medium border-b-2 transition-colors ${
                        prSubTab === 'conversation'
                          ? 'border-[#0A84FF] text-white'
                          : 'border-transparent text-white/45 hover:text-white/80'
                      }`}
                    >
                      <span>Conversation</span>
                      <span className="text-[11px] font-mono text-white/45">
                        {combinedPrComments.length}
                      </span>
                    </button>

                    <button
                      onClick={() => setPrSubTab('files')}
                      className={`pb-2.5 flex items-center gap-1.5 text-[12.5px] font-medium border-b-2 transition-colors ${
                        prSubTab === 'files'
                          ? 'border-[#0A84FF] text-white'
                          : 'border-transparent text-white/45 hover:text-white/80'
                      }`}
                    >
                      <span>Files changed</span>
                      <span className="text-[11px] font-mono text-white/45">
                        {activePr.files.length}
                      </span>
                    </button>
                  </div>

                  {/* Submit Review Action + Clean Popover */}
                  <div className="relative pb-2">
                    <button
                      onClick={() => setShowSubmitReviewPopover((prev) => !prev)}
                      className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-[#0A84FF] hover:bg-[#1E8FFF] text-white text-[11.5px] font-medium transition-colors"
                    >
                      <span>Submit review…</span>
                      <ChevronDown className="w-3.5 h-3.5 opacity-85" />
                    </button>

                    {showSubmitReviewPopover && (
                      <div className="absolute right-0 top-9 w-80 bg-[#181B22]/95 backdrop-blur-2xl border border-white/[0.12] rounded-2xl p-4 shadow-[0_24px_60px_rgba(0,0,0,0.85)] z-30 space-y-3">
                        <div className="flex items-center justify-between">
                          <span className="text-[13px] font-semibold text-white">Finish your review</span>
                          <button
                            onClick={() => setShowSubmitReviewPopover(false)}
                            className="p-1 rounded-md text-white/45 hover:text-white"
                          >
                            <X className="w-3.5 h-3.5" />
                          </button>
                        </div>

                        <textarea
                          rows={3}
                          value={reviewSummaryDraft}
                          onChange={(e) => setReviewSummaryDraft(e.target.value)}
                          placeholder="Leave a review summary comment…"
                          className="w-full bg-black/30 border border-white/[0.08] focus:border-[#0A84FF]/60 rounded-xl p-2.5 text-[12px] text-white placeholder-white/35 focus:outline-none resize-none"
                        />

                        <div className="space-y-1 text-[12px]">
                          {[
                            { id: 'comment', label: 'Comment', desc: 'General feedback without approval' },
                            { id: 'approve', label: 'Approve', desc: 'Approve merging these changes' },
                            { id: 'changes', label: 'Request changes', desc: 'Must be addressed before merging' },
                          ].map((opt) => (
                            <label
                              key={opt.id}
                              onClick={() => setReviewVerdict(opt.id)}
                              className={`flex items-start gap-2.5 p-2 rounded-xl cursor-pointer transition-colors ${
                                reviewVerdict === opt.id
                                  ? 'bg-white/[0.08]'
                                  : 'hover:bg-white/[0.04]'
                              }`}
                            >
                              <input
                                type="radio"
                                checked={reviewVerdict === opt.id}
                                onChange={() => setReviewVerdict(opt.id)}
                                className="mt-0.5 accent-[#0A84FF]"
                              />
                              <div>
                                <div className="font-medium text-white">{opt.label}</div>
                                <div className="text-[10.5px] text-white/45">{opt.desc}</div>
                              </div>
                            </label>
                          ))}
                        </div>

                        <div className="flex justify-end gap-2 pt-1">
                          <button
                            onClick={() => setShowSubmitReviewPopover(false)}
                            className="px-3 py-1 rounded-lg bg-white/[0.06] hover:bg-white/[0.1] text-[12px] text-white/80"
                          >
                            Cancel
                          </button>
                          <button
                            onClick={() => {
                              if (reviewSummaryDraft.trim()) {
                                setPrCommentsMap((prev) => ({
                                  ...prev,
                                  [activePr.number]: [
                                    ...(prev[activePr.number] || []),
                                    {
                                      id: `rev-${Date.now()}`,
                                      author: 'Jdrew001',
                                      role: `Review · ${reviewVerdict.toUpperCase()}`,
                                      time: 'Just now',
                                      body: reviewSummaryDraft.trim()
                                    }
                                  ]
                                }));
                              }
                              setReviewSummaryDraft('');
                              setShowSubmitReviewPopover(false);
                              triggerToast(`Submitted review (${reviewVerdict}) on #${activePr.number}`);
                            }}
                            className="px-3.5 py-1 rounded-lg bg-[#0A84FF] hover:bg-[#1E8FFF] text-white text-[12px] font-medium"
                          >
                            Submit
                          </button>
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              </div>

              {/* SUB-VIEW A: FILES CHANGED SPLIT REVIEW WORKSPACE */}
              {prSubTab === 'files' ? (
                <div className="flex-1 flex flex-col min-h-0">
                  {/* Quiet Review Progress Bar */}
                  <div className="h-9 px-5 bg-white/[0.015] border-b border-white/[0.05] flex items-center justify-between gap-4 shrink-0">
                    <div className="flex items-center gap-3">
                      <span className="font-mono text-[11px] text-white/60">
                        {reviewedCountForPr} of {activePr.files.length} reviewed
                      </span>
                      <div className="w-28 h-1 rounded-full bg-white/[0.08] overflow-hidden">
                        <div
                          style={{
                            width: `${Math.round(
                              (reviewedCountForPr / Math.max(activePr.files.length, 1)) * 100
                            )}%`
                          }}
                          className="h-full bg-emerald-400 rounded-full transition-all duration-300"
                        />
                      </div>
                    </div>

                    <button
                      onClick={handleJumpNextUnreviewed}
                      className="inline-flex items-center gap-1 text-[11.5px] font-medium text-[#64B5FF] hover:text-sky-300 transition-colors"
                    >
                      <span>Next unreviewed</span>
                      <ArrowRight className="w-3.5 h-3.5" strokeWidth={1.75} />
                    </button>
                  </div>

                  {/* Split Content: Calm Changed Files List (252px) + Code Diff */}
                  <div className="flex-1 flex min-h-0 overflow-hidden">
                    <div className="w-[252px] bg-[#13151B] border-r border-white/[0.06] flex flex-col shrink-0">
                      <div className="p-2.5 border-b border-white/[0.05] space-y-2">
                        <div className="relative flex items-center">
                          <Search
                            className="w-3 h-3 text-white/35 absolute left-2.5 pointer-events-none"
                            strokeWidth={1.6}
                          />
                          <input
                            type="text"
                            value={prFileFilter}
                            onChange={(e) => setPrFileFilter(e.target.value)}
                            placeholder="Filter files…"
                            className="w-full bg-black/25 border border-white/[0.06] focus:border-[#0A84FF]/60 rounded-[6px] pl-7 pr-2 py-1 text-[11.5px] text-white placeholder-white/35 focus:outline-none"
                          />
                        </div>

                        <div className="grid grid-cols-2 bg-black/30 p-0.5 rounded-[6px] border border-white/[0.05]">
                          <button
                            onClick={() => setPrFileStatusTab('all')}
                            className={`py-0.5 rounded-[4px] text-[11px] font-medium transition-all ${
                              prFileStatusTab === 'all'
                                ? 'bg-white/[0.11] text-white'
                                : 'text-white/45 hover:text-white/75'
                            }`}
                          >
                            All ({activePr.files.length})
                          </button>
                          <button
                            onClick={() => setPrFileStatusTab('unreviewed')}
                            className={`py-0.5 rounded-[4px] text-[11px] font-medium transition-all ${
                              prFileStatusTab === 'unreviewed'
                                ? 'bg-white/[0.11] text-white'
                                : 'text-white/45 hover:text-white/75'
                            }`}
                          >
                            Remaining
                          </button>
                        </div>
                      </div>

                      <div className="flex-1 overflow-y-auto p-1.5 space-y-1">
                        {groupedPrFolders.map((group) => {
                          const isCollapsed = collapsedPrFolders[group.folder];
                          return (
                            <div key={group.folder} className="space-y-0.5">
                              <button
                                onClick={() =>
                                  setCollapsedPrFolders((prev) => ({
                                    ...prev,
                                    [group.folder]: !isCollapsed
                                  }))
                                }
                                className="w-full flex items-center justify-between gap-1.5 px-2 py-1 rounded-[6px] hover:bg-white/[0.04] text-left transition-colors"
                              >
                                <div className="flex items-center gap-1.5 min-w-0">
                                  <ChevronDown
                                    className={`w-3 h-3 text-white/35 shrink-0 transition-transform ${
                                      isCollapsed ? '-rotate-90' : ''
                                    }`}
                                  />
                                  <span
                                    title={group.folder}
                                    className="font-mono text-[10.5px] text-white/50 truncate"
                                  >
                                    {group.folder}
                                  </span>
                                </div>
                                <span className="font-mono text-[10px] text-white/30 shrink-0">
                                  {group.files.length}
                                </span>
                              </button>

                              {!isCollapsed && (
                                <div className="pl-2 space-y-0.5">
                                  {group.files.map((file) => {
                                    const isSelected = file.id === activePrFile?.id;
                                    const isReviewed = !!reviewedFileIds[file.id];
                                    return (
                                      <button
                                        key={file.id}
                                        onClick={() => {
                                          setSelectedPrFileId(file.id);
                                          setActiveCommentLine(null);
                                        }}
                                        className={`w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-[6px] text-left transition-colors ${
                                          isSelected
                                            ? 'bg-[#0A84FF]/16 text-[#64B5FF] font-medium'
                                            : 'hover:bg-white/[0.045] text-white/75'
                                        }`}
                                      >
                                        <div className="flex items-center gap-1.5 min-w-0">
                                          {isReviewed && (
                                            <Check className="w-3 h-3 text-emerald-400 shrink-0" strokeWidth={2.2} />
                                          )}
                                          <span
                                            className={`font-mono text-[11.5px] truncate ${
                                              isReviewed ? 'text-white/40 line-through' : ''
                                            }`}
                                          >
                                            {file.name}
                                          </span>
                                        </div>
                                        <span className="font-mono text-[10px] text-white/35 shrink-0">
                                          +{file.additions}
                                        </span>
                                      </button>
                                    );
                                  })}
                                </div>
                              )}
                            </div>
                          );
                        })}
                      </div>
                    </div>

                    {/* Right Code Diff Inspector */}
                    {activePrFile && (
                      <div className="flex-1 flex flex-col min-w-0 bg-[#0E1014]">
                        <div className="px-4 py-2 bg-[#13151B] border-b border-white/[0.06] flex items-center justify-between gap-3 shrink-0 flex-wrap">
                          <div className="font-mono text-[12px] truncate" title={activePrFile.path}>
                            <span className="text-white/40">{activePrFile.folder}/</span>
                            <span className="text-white font-semibold">{activePrFile.name}</span>
                            <span className="ml-2.5 text-[11px] text-emerald-400/90">
                              +{activePrFile.additions}
                            </span>
                          </div>

                          <div className="flex items-center gap-2 shrink-0">
                            <div className="hidden sm:flex items-center bg-black/30 p-0.5 rounded-[6px] border border-white/[0.06]">
                              <button
                                onClick={() => setDiffLayoutMode('unified')}
                                className={`px-2 py-0.5 rounded-[4px] text-[11px] font-medium transition-colors ${
                                  diffLayoutMode === 'unified'
                                    ? 'bg-white/[0.12] text-white'
                                    : 'text-white/50 hover:text-white/80'
                                }`}
                              >
                                Unified
                              </button>
                              <button
                                onClick={() => setDiffLayoutMode('split')}
                                className={`px-2 py-0.5 rounded-[4px] text-[11px] font-medium transition-colors ${
                                  diffLayoutMode === 'split'
                                    ? 'bg-white/[0.12] text-white'
                                    : 'text-white/50 hover:text-white/80'
                                }`}
                              >
                                Split
                              </button>
                            </div>

                            <button
                              onClick={() => setWrapDiffLines((prev) => !prev)}
                              title="Toggle Line Wrap"
                              className={`p-1.5 rounded-[6px] border transition-colors ${
                                wrapDiffLines
                                  ? 'bg-white/[0.12] border-white/[0.14] text-white'
                                  : 'bg-white/[0.04] border-white/[0.06] text-white/55 hover:text-white'
                              }`}
                            >
                              <WrapText className="w-3.5 h-3.5" />
                            </button>

                            <button
                              onClick={() => toggleFileReviewed(activePrFile.id, true)}
                              className={`inline-flex items-center gap-1.5 px-2.5 py-1 rounded-[7px] text-[11.5px] font-medium border transition-all ${
                                reviewedFileIds[activePrFile.id]
                                  ? 'bg-emerald-500/15 border-emerald-400/35 text-emerald-300'
                                  : 'bg-white/[0.05] hover:bg-white/[0.09] border-white/[0.08] text-white/80'
                              }`}
                            >
                              <Check className="w-3 h-3" strokeWidth={2.2} />
                              <span>Viewed</span>
                            </button>
                          </div>
                        </div>

                        <div className="flex-1 overflow-auto font-mono text-[12px] leading-[1.65]">
                          <div className="grid grid-cols-[46px_46px_26px_1fr] bg-[#12141A] border-b border-white/[0.06] text-[10.5px] text-white/35 select-none">
                            <div className="py-1 text-right pr-2">Old</div>
                            <div className="py-1 text-right pr-2 border-r border-white/[0.06]">New</div>
                            <div />
                            <div className="py-1 px-3 text-sky-300/90">
                              {activePrFile.hunkHeader || '@@ -0,0 +1,12 @@'}
                            </div>
                          </div>

                          <div>
                            {(
                              activePrFile.lines || [
                                { oldNum: null, newNum: 1, type: 'add', code: `// Generated file: ${activePrFile.path}` },
                                { oldNum: null, newNum: 2, type: 'add', code: "import { Component, OnInit } from '@angular/core';" },
                                { oldNum: null, newNum: 3, type: 'add', code: '' },
                                { oldNum: null, newNum: 4, type: 'add', code: `export class ${activePrFile.name.split('.')[0].replace(/-/g, '')} implements OnInit {` },
                                { oldNum: null, newNum: 5, type: 'add', code: '  ngOnInit(): void {}' },
                                { oldNum: null, newNum: 6, type: 'add', code: '}' },
                              ]
                            ).map((line, idx) => {
                              const lineKey = `${activePrFile.id}-${line.newNum ?? line.oldNum ?? idx}`;
                              const isAdd = line.type === 'add';
                              return (
                                <React.Fragment key={lineKey}>
                                  <div
                                    className={`group grid grid-cols-[46px_46px_26px_1fr] items-start transition-colors ${
                                      isAdd
                                        ? 'bg-emerald-500/[0.08] hover:bg-emerald-500/[0.13]'
                                        : 'hover:bg-white/[0.03]'
                                    }`}
                                  >
                                    <span className="py-0.5 pr-2 text-right text-white/30 select-none">
                                      {line.oldNum ?? ''}
                                    </span>
                                    <span
                                      className={`py-0.5 pr-2 text-right select-none border-r border-white/[0.06] ${
                                        isAdd ? 'text-emerald-400/80' : 'text-white/30'
                                      }`}
                                    >
                                      {line.newNum ?? ''}
                                    </span>

                                    <div className="relative flex items-center justify-center py-0.5 select-none">
                                      <span className={isAdd ? 'text-emerald-400 font-bold' : 'text-transparent'}>
                                        +
                                      </span>
                                      <button
                                        onClick={() => {
                                          setActiveCommentLine(lineKey);
                                          setLineCommentDraft('');
                                        }}
                                        title="Add inline review comment"
                                        className="opacity-0 group-hover:opacity-100 absolute left-0.5 w-5 h-5 rounded-md bg-[#0A84FF] text-white flex items-center justify-center shadow-md transition-opacity"
                                      >
                                        <Plus className="w-3 h-3" strokeWidth={2.5} />
                                      </button>
                                    </div>

                                    <pre
                                      className={`py-0.5 px-3 ${
                                        wrapDiffLines ? 'whitespace-pre-wrap break-all' : 'whitespace-pre'
                                      } ${isAdd ? 'text-emerald-100' : 'text-white/80'}`}
                                    >
                                      {highlightTsLine(line.code)}
                                    </pre>
                                  </div>

                                  {activeCommentLine === lineKey && (
                                    <div className="p-3 bg-[#161922] border-y border-sky-500/30 font-sans space-y-2.5">
                                      <div className="flex items-center justify-between text-[11.5px] text-sky-300">
                                        <span>
                                          Commenting on <strong className="font-mono">{activePrFile.name}</strong> line{' '}
                                          {line.newNum ?? line.oldNum}
                                        </span>
                                        <button
                                          onClick={() => setActiveCommentLine(null)}
                                          className="text-white/45 hover:text-white"
                                        >
                                          <X className="w-3.5 h-3.5" />
                                        </button>
                                      </div>
                                      <textarea
                                        rows={2}
                                        autoFocus
                                        value={lineCommentDraft}
                                        onChange={(e) => setLineCommentDraft(e.target.value)}
                                        placeholder="Write an inline review comment…"
                                        className="w-full bg-black/40 border border-white/[0.1] focus:border-[#0A84FF] rounded-xl p-2.5 text-[12px] text-white placeholder-white/35 focus:outline-none resize-none"
                                      />
                                      <div className="flex justify-end gap-2">
                                        <button
                                          onClick={() => setActiveCommentLine(null)}
                                          className="px-2.5 py-1 rounded-lg bg-white/[0.06] text-[11.5px] text-white/75"
                                        >
                                          Cancel
                                        </button>
                                        <button
                                          onClick={() => {
                                            if (!lineCommentDraft.trim()) return;
                                            setPrCommentsMap((prev) => ({
                                              ...prev,
                                              [activePr.number]: [
                                                ...(prev[activePr.number] || []),
                                                {
                                                  id: `line-${Date.now()}`,
                                                  author: 'Jdrew001',
                                                  role: `Inline · ${activePrFile.name}:${line.newNum ?? line.oldNum}`,
                                                  time: 'Just now',
                                                  body: lineCommentDraft.trim()
                                                }
                                              ]
                                            }));
                                            setActiveCommentLine(null);
                                            setLineCommentDraft('');
                                            triggerToast('Added inline review comment');
                                          }}
                                          className="px-3 py-1 rounded-lg bg-[#0A84FF] text-white text-[11.5px] font-medium"
                                        >
                                          Add review comment
                                        </button>
                                      </div>
                                    </div>
                                  )}
                                </React.Fragment>
                              );
                            })}
                          </div>
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              ) : (
                /* SUB-VIEW B: PR CONVERSATION & CI CHECKS TIMELINE */
                <div className="flex-1 overflow-y-auto p-6">
                  <div className="max-w-2xl mx-auto space-y-4">
                    <div className="p-4 rounded-xl bg-white/[0.03] border border-white/[0.06] space-y-2">
                      <div className="flex items-center justify-between text-[11.5px] text-white/45">
                        <span className="font-medium text-white/80">{activePr.author} · Description</span>
                        <span>{activePr.openedAt}</span>
                      </div>
                      <p className="text-[13px] text-white/75 leading-relaxed">{activePr.summary}</p>
                    </div>

                    <div className="px-4 py-3 rounded-xl bg-white/[0.025] border border-white/[0.06] flex items-center justify-between">
                      <div className="flex items-center gap-2.5">
                        <span className="w-2 h-2 rounded-full bg-emerald-400" />
                        <span className="text-[12.5px] font-medium text-white/85">
                          All 4 checks passing
                        </span>
                      </div>
                      <span className="font-mono text-[11px] text-white/45">Build · Lint · Tests · Preview</span>
                    </div>

                    {combinedPrComments.map((c) => (
                      <div
                        key={c.id}
                        className="p-4 rounded-xl bg-white/[0.025] border border-white/[0.06] space-y-1.5"
                      >
                        <div className="flex items-center justify-between text-[11.5px]">
                          <div className="flex items-center gap-2">
                            <span className="font-medium text-white/90">{c.author}</span>
                            <span className="font-mono text-[10.5px] text-white/40">{c.role}</span>
                          </div>
                          <span className="text-white/40">{c.time}</span>
                        </div>
                        <p className="text-[12.5px] text-white/75 leading-relaxed">{c.body}</p>
                      </div>
                    ))}

                    <div className="p-3.5 rounded-xl bg-[#14161C] border border-white/[0.07] space-y-2.5">
                      <textarea
                        rows={3}
                        value={generalCommentDraft}
                        onChange={(e) => setGeneralCommentDraft(e.target.value)}
                        placeholder="Leave a comment on this pull request…"
                        className="w-full bg-black/25 border border-white/[0.06] focus:border-[#0A84FF]/60 rounded-lg p-2.5 text-[12.5px] text-white placeholder-white/35 focus:outline-none resize-none"
                      />
                      <div className="flex justify-end">
                        <button
                          onClick={() => {
                            if (!generalCommentDraft.trim()) return;
                            setPrCommentsMap((prev) => ({
                              ...prev,
                              [activePr.number]: [
                                ...(prev[activePr.number] || []),
                                {
                                  id: `msg-${Date.now()}`,
                                  author: 'Jdrew001',
                                  role: 'Maintainer',
                                  time: 'Just now',
                                  body: generalCommentDraft.trim()
                                }
                              ]
                            }));
                            setGeneralCommentDraft('');
                            triggerToast('Posted comment');
                          }}
                          className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full bg-[#0A84FF] hover:bg-[#1E8FFF] text-white text-[12px] font-medium"
                        >
                          <Send className="w-3 h-3" />
                          <span>Comment</span>
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              )}
            </main>
          </div>
        ) : (
        <div className="flex-1 flex min-h-0 overflow-hidden relative">
          {/* -----------------------------------------------------------------
              LEFT PANE: CALM macOS FINDER / XCODE SOURCE CONTROL NAVIGATOR
          ----------------------------------------------------------------- */}
          {!sidebarCollapsed && renderCalmSourceList('graph')}

          {/* -----------------------------------------------------------------
              CENTER PANE: CALM PINNED BAR + PRECISION COMMIT STREAM
          ----------------------------------------------------------------- */}
          <main className="flex-1 bg-[#101216] flex flex-col min-w-0">
            {/* Whisper-Quiet Floating Pinned Refs Bar */}
            <div className="h-9 bg-white/[0.015] border-b border-white/[0.05] px-3.5 flex items-center justify-between gap-2 shrink-0">
              <div className="flex items-center gap-2 overflow-x-auto no-scrollbar">
                <button
                  onClick={() => {
                    setActiveTab('app');
                    setWorkspaceMode('diff');
                  }}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-white/[0.06] hover:bg-white/[0.1] text-[11px] font-medium text-white/80 transition-colors shrink-0"
                >
                  <ChevronLeft className="w-3 h-3 text-white/50" />
                  <span>Commit 37108c6</span>
                </button>

                <span className="text-[11px] text-white/35 shrink-0">Pinned:</span>

                <button
                  onClick={() => setSelectedSha('c4f19a8')}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-white/[0.04] hover:bg-white/[0.08] font-mono text-[11px] text-white/70 transition-colors shrink-0"
                >
                  <span>main</span>
                  <span className="text-white/35">↓12</span>
                </button>

                <button
                  onClick={() => setSelectedSha('83289c2')}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#0A84FF]/15 text-[#64B5FF] font-mono text-[11px] font-medium transition-colors shrink-0"
                >
                  <span>feature/mobile-production-qa-process</span>
                </button>

                <button
                  onClick={() => setSelectedSha('c4f19a8')}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-white/[0.04] hover:bg-white/[0.08] font-mono text-[11px] text-white/65 transition-colors shrink-0"
                >
                  <span>feature/unified-care-backlog</span>
                  <span className="text-white/35">↓3</span>
                </button>
              </div>

              {commitSearch && (
                <button
                  onClick={() => setCommitSearch('')}
                  className="text-[11px] text-[#64B5FF] hover:underline font-medium shrink-0"
                >
                  Clear ({filteredCommits.length})
                </button>
              )}
            </div>

            {/* Precision Table Column Headers */}
            <div className="h-8 bg-[#13151B] border-b border-white/[0.05] px-3.5 grid grid-cols-[84px_1fr_132px_96px] items-center text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/35 shrink-0">
              <div>Graph</div>
              <div>Ref / Commit Message</div>
              <div>Author</div>
              <div className="text-right">Date</div>
            </div>

            {/* Airy 40px Commit Rows with Clean Vector Subway Rail Graph */}
            <div className="flex-1 overflow-y-auto divide-y divide-white/[0.035]">
              {filteredCommits.map((commit, idx) => {
                const isSelected = commit.sha === selectedSha;
                const laneX = (lane) => 16 + lane * 20;
                const nodeColor = LANE_COLORS[commit.lane % LANE_COLORS.length];

                return (
                  <div
                    key={commit.sha}
                    onClick={() => setSelectedSha(commit.sha)}
                    className={`group relative grid grid-cols-[84px_1fr_132px_96px] items-center h-[40px] px-3.5 cursor-pointer transition-colors ${
                      isSelected ? 'bg-white/[0.065]' : 'hover:bg-white/[0.03]'
                    }`}
                  >
                    {isSelected && (
                      <span className="absolute left-0 top-1.5 bottom-1.5 w-[2.5px] rounded-r-full bg-[#0A84FF]" />
                    )}

                    {/* Column 1: Clean Vector Subway Rail Graph */}
                    <div className="h-full flex items-center">
                      <svg width="80" height="40" className="overflow-visible">
                        {commit.activeLanes.map((l) => (
                          <line
                            key={l}
                            x1={laneX(l)}
                            y1={idx === 0 && l === commit.lane ? 20 : 0}
                            x2={laneX(l)}
                            y2={idx === filteredCommits.length - 1 && l === commit.lane ? 20 : 40}
                            stroke={LANE_COLORS[l % LANE_COLORS.length]}
                            strokeWidth="1.75"
                            strokeOpacity={l === commit.lane ? 0.85 : 0.35}
                          />
                        ))}

                        {commit.branchFrom !== null && (
                          <path
                            d={`M ${laneX(commit.branchFrom)} 40 C ${laneX(commit.branchFrom)} 24, ${laneX(
                              commit.lane
                            )} 28, ${laneX(commit.lane)} 20`}
                            fill="none"
                            stroke={nodeColor}
                            strokeWidth="1.75"
                            strokeOpacity="0.8"
                          />
                        )}

                        {commit.mergeTo !== null && (
                          <path
                            d={`M ${laneX(commit.lane)} 20 C ${laneX(commit.lane)} 28, ${laneX(
                              commit.mergeTo
                            )} 24, ${laneX(commit.mergeTo)} 40`}
                            fill="none"
                            stroke={nodeColor}
                            strokeWidth="1.75"
                            strokeOpacity="0.8"
                          />
                        )}

                        {commit.isHead && (
                          <circle
                            cx={laneX(commit.lane)}
                            cy={20}
                            r={8.5}
                            fill="rgba(10, 132, 255, 0.14)"
                            stroke="#0A84FF"
                            strokeWidth="1.25"
                          />
                        )}

                        <circle
                          cx={laneX(commit.lane)}
                          cy={20}
                          r={commit.isHead ? 4.5 : commit.isMerge ? 4.5 : 3.75}
                          fill={commit.isMerge ? '#101216' : nodeColor}
                          stroke={commit.isMerge ? nodeColor : '#101216'}
                          strokeWidth={commit.isMerge ? 1.75 : 1.5}
                        />
                      </svg>
                    </div>

                    {/* Column 2: Quiet Ref Pills + Uncrushed Commit Message */}
                    <div className="flex items-center gap-2 min-w-0 pr-3">
                      {commit.refs.map((ref) => {
                        const isHeadRef = ref.type === 'head';
                        return (
                          <span
                            key={ref.label}
                            title={ref.label}
                            className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-[5px] font-mono text-[11px] shrink-0 max-w-[220px] ${
                              isHeadRef
                                ? 'bg-[#0A84FF]/16 text-[#64B5FF] font-medium'
                                : 'bg-white/[0.045] text-white/65'
                            }`}
                          >
                            <span className="truncate">{ref.label}</span>
                            {ref.behind && (
                              <span className="text-[10px] text-white/35 ml-0.5">↓{ref.behind}</span>
                            )}
                          </span>
                        );
                      })}

                      <span
                        className={`text-[12.5px] truncate ${
                          isSelected ? 'text-white font-medium' : 'text-white/80'
                        }`}
                      >
                        {commit.message}
                      </span>

                      {commit.unpushed && (
                        <span className="text-[10.5px] font-mono text-[#64B5FF] shrink-0">
                          · Unpushed
                        </span>
                      )}
                    </div>

                    {/* Column 3: Compact Author Attribution */}
                    <div className="flex items-center gap-2 min-w-0 pr-2">
                      <div className="w-4 h-4 rounded-full bg-white/[0.1] text-[8.5px] font-semibold text-white/80 flex items-center justify-center shrink-0">
                        DA
                      </div>
                      <span className="text-[12px] text-white/50 truncate">{commit.author}</span>
                    </div>

                    {/* Column 4: Right-Aligned Tabular Date */}
                    <div className="text-right font-mono text-[11px] text-white/40 tabular-nums whitespace-nowrap">
                      {commit.dateShort}
                    </div>
                  </div>
                );
              })}
            </div>
          </main>

          {/* -----------------------------------------------------------------
              RIGHT PANE: CALM macOS INSPECTOR PANE (316px)
          ----------------------------------------------------------------- */}
          <aside className="w-[316px] bg-[#14161C]/90 backdrop-blur-2xl border-l border-white/[0.06] flex flex-col shrink-0">
            {/* Inspector Header & Calm Grouped Worktree Card */}
            <div className="p-4 border-b border-white/[0.05] space-y-4">
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    {selectedCommit.unpushed ? 'Unpushed Commit' : 'Commit'}
                  </span>
                  <button
                    onClick={() => triggerToast(`Copied SHA ${selectedCommit.sha}`)}
                    title="Copy full SHA"
                    className="inline-flex items-center gap-1 px-2 py-0.5 rounded-[6px] bg-white/[0.05] hover:bg-white/[0.1] font-mono text-[11px] text-white/80 transition-colors"
                  >
                    <span>{selectedCommit.sha}</span>
                    <Copy className="w-2.5 h-2.5 text-white/45" strokeWidth={1.6} />
                  </button>
                </div>

                {/* Commit Title + Subtle Inline Edit */}
                <div className="group flex items-start justify-between gap-2">
                  {isEditingMessage && selectedCommit.unpushed ? (
                    <div className="flex-1 flex items-center gap-1.5">
                      <input
                        type="text"
                        autoFocus
                        value={draftMessage}
                        onChange={(e) => setDraftMessage(e.target.value)}
                        onKeyDown={(e) => {
                          if (e.key === 'Enter') {
                            setHeadMessage(draftMessage.trim() || 'UPdates');
                            setIsEditingMessage(false);
                            triggerToast('Amended commit message');
                          }
                          if (e.key === 'Escape') setIsEditingMessage(false);
                        }}
                        className="flex-1 bg-black/40 border border-[#0A84FF]/60 rounded-lg px-2.5 py-1 text-[13.5px] font-semibold text-white focus:outline-none"
                      />
                      <button
                        onClick={() => {
                          setHeadMessage(draftMessage.trim() || 'UPdates');
                          setIsEditingMessage(false);
                          triggerToast('Amended commit message');
                        }}
                        className="px-2.5 py-1 rounded-lg bg-[#0A84FF] text-white text-[11.5px] font-medium"
                      >
                        Done
                      </button>
                    </div>
                  ) : (
                    <>
                      <h2 className="text-[14.5px] font-semibold text-white tracking-tight leading-snug break-words">
                        {selectedCommit.message}
                      </h2>
                      {selectedCommit.unpushed && (
                        <button
                          onClick={() => {
                            setDraftMessage(headMessage);
                            setIsEditingMessage(true);
                          }}
                          title="Edit commit message"
                          className="opacity-50 group-hover:opacity-100 p-1 rounded-md hover:bg-white/[0.08] text-white/60 hover:text-white transition-all shrink-0"
                        >
                          <Edit3 className="w-3.5 h-3.5" strokeWidth={1.6} />
                        </button>
                      )}
                    </>
                  )}
                </div>

                <div className="flex items-center gap-1.5 text-[11.5px] text-white/50">
                  <span className="text-white/80 font-medium">{selectedCommit.author}</span>
                  <span>·</span>
                  <span className="truncate">{selectedCommit.dateFull}</span>
                </div>
              </div>

              {/* Quiet Worktree Card */}
              {selectedCommit.worktreeCheckedOut && (
                <div className="p-3 rounded-xl bg-white/[0.03] border border-white/[0.06] space-y-2.5">
                  <div className="flex items-center justify-between gap-2">
                    <div className="min-w-0">
                      <div className="text-[10px] font-semibold uppercase tracking-[0.06em] text-white/40">
                        Active Worktree
                      </div>
                      <div className="font-mono text-[12px] font-medium text-white truncate mt-0.5">
                        feature/mobile-production-qa-process
                      </div>
                    </div>

                    <button
                      onClick={() =>
                        triggerToast('Published branch to origin/feature/mobile-production-qa-process')
                      }
                      className="px-3 py-1 rounded-full bg-[#0A84FF] hover:bg-[#1E8FFF] text-white text-[11.5px] font-medium transition-colors shrink-0"
                    >
                      Publish
                    </button>
                  </div>

                  <div className="flex items-center gap-1.5 text-[11px] text-white/50 pt-2 border-t border-white/[0.05]">
                    <span className="w-1.5 h-1.5 rounded-full bg-emerald-400 shrink-0" />
                    <span>Checked out in this worktree</span>
                  </div>
                </div>
              )}

              {/* Parent Commit Link */}
              {selectedCommit.parentSha && (
                <div className="flex items-center justify-between text-[11.5px]">
                  <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    Parent
                  </span>
                  <button
                    onClick={() => setSelectedSha(selectedCommit.parentSha)}
                    className="font-mono text-white/65 hover:text-[#64B5FF] transition-colors"
                  >
                    {selectedCommit.parentSha}
                  </button>
                </div>
              )}
            </div>

            {/* Changed Files Header + Calm Segmented Switch */}
            <div className="px-4 py-2.5 border-b border-white/[0.05] space-y-2">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <span className="text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    Changed Files
                  </span>
                  <span className="font-mono text-[11px] text-emerald-400/90">
                    +{selectedCommit.totalAdded.toLocaleString()}
                  </span>
                </div>

                <button
                  onClick={() => setViewAllFiles((prev) => !prev)}
                  className="text-[11px] text-white/45 hover:text-white/80 transition-colors"
                >
                  {viewAllFiles ? 'Compact' : 'View all'}
                </button>
              </div>

              <div className="grid grid-cols-2 bg-black/35 p-0.5 rounded-[7px] border border-white/[0.06]">
                <button
                  onClick={() => setFileViewMode('path')}
                  className={`py-1 rounded-[5px] text-[11px] font-medium transition-all ${
                    fileViewMode === 'path'
                      ? 'bg-white/[0.12] text-white shadow-xs'
                      : 'text-white/50 hover:text-white/80'
                  }`}
                >
                  Path
                </button>
                <button
                  onClick={() => setFileViewMode('tree')}
                  className={`py-1 rounded-[5px] text-[11px] font-medium transition-all ${
                    fileViewMode === 'tree'
                      ? 'bg-white/[0.12] text-white shadow-xs'
                      : 'text-white/50 hover:text-white/80'
                  }`}
                >
                  Tree
                </button>
              </div>
            </div>

            {/* Airy Changed Files List */}
            <div className="flex-1 overflow-y-auto p-2.5 space-y-0.5">
              {fileViewMode === 'path' ? (
                displayedFiles.map((file) => {
                  const lastSlash = file.path.lastIndexOf('/');
                  const dirPrefix = lastSlash !== -1 ? file.path.slice(0, lastSlash + 1) : '';
                  const fileName = lastSlash !== -1 ? file.path.slice(lastSlash + 1) : file.path;

                  return (
                    <button
                      key={file.path}
                      onClick={() => setPreviewFile(file)}
                      title={file.path}
                      className="w-full flex items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg hover:bg-white/[0.05] text-left transition-colors group"
                    >
                      <div className="font-mono text-[11.5px] truncate">
                        {dirPrefix && (
                          <span className="text-white/30 group-hover:text-white/45">{dirPrefix}</span>
                        )}
                        <span className="text-white/85 font-medium group-hover:text-white">
                          {fileName}
                        </span>
                      </div>

                      <span className="text-[10.5px] font-mono text-emerald-400/80 shrink-0">
                        A
                      </span>
                    </button>
                  );
                })
              ) : (
                <div className="py-0.5">{renderTreeNodes(fileTree)}</div>
              )}
            </div>
          </aside>

          {/* =================================================================
              INTERACTIVE APPLE HIG DESIGN NOTES OVERLAY
          ================================================================= */}
          {showDesignNotes && (
            <div className="absolute inset-0 bg-black/55 backdrop-blur-xs z-30 flex items-end justify-center p-6">
              {APPLE_HIG_NOTES.map((item) => {
                const isCurrent = item.id === activeNoteId;
                return (
                  <button
                    key={item.id}
                    onClick={() => setActiveNoteId(item.id)}
                    className={`hidden md:flex absolute ${item.position} w-7 h-7 rounded-full items-center justify-center font-mono text-[12px] font-bold transition-all shadow-lg ${
                      isCurrent
                        ? 'bg-[#0A84FF] text-white scale-125 ring-4 ring-[#0A84FF]/30'
                        : 'bg-[#1C1F26] text-white/85 border border-white/25 hover:scale-110'
                    }`}
                  >
                    {item.id}
                  </button>
                );
              })}

              <div className="w-full max-w-2xl bg-[#181B22]/95 backdrop-blur-2xl border border-white/[0.14] rounded-2xl p-5 shadow-2xl space-y-4">
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-2">
                    <span className="px-2 py-0.5 rounded-md bg-[#0A84FF]/20 text-sky-300 font-mono text-[11px] font-semibold">
                      macOS HIG {activeNoteId} / {APPLE_HIG_NOTES.length}
                    </span>
                    <span className="text-[12px] text-white/50">
                      {APPLE_HIG_NOTES[activeNoteId - 1].area}
                    </span>
                  </div>
                  <button
                    onClick={() => setShowDesignNotes(false)}
                    className="p-1 rounded-lg text-white/50 hover:text-white hover:bg-white/[0.08]"
                  >
                    <X className="w-4 h-4" />
                  </button>
                </div>

                <div>
                  <h3 className="text-[15.5px] font-semibold text-white mb-2.5">
                    {APPLE_HIG_NOTES[activeNoteId - 1].title}
                  </h3>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-[12.5px] leading-relaxed">
                    <div className="p-3 rounded-xl bg-white/[0.03] border border-white/[0.07] text-white/60">
                      {APPLE_HIG_NOTES[activeNoteId - 1].before}
                    </div>
                    <div className="p-3 rounded-xl bg-[#0A84FF]/12 border border-[#0A84FF]/25 text-sky-100">
                      {APPLE_HIG_NOTES[activeNoteId - 1].after}
                    </div>
                  </div>
                </div>

                <div className="flex items-center justify-between pt-1">
                  <div className="flex items-center gap-1.5">
                    {APPLE_HIG_NOTES.map((u) => (
                      <button
                        key={u.id}
                        onClick={() => setActiveNoteId(u.id)}
                        className={`h-1.5 rounded-full transition-all ${
                          u.id === activeNoteId ? 'w-6 bg-[#0A84FF]' : 'w-1.5 bg-white/20 hover:bg-white/40'
                        }`}
                      />
                    ))}
                  </div>
                  <div className="flex items-center gap-2">
                    <button
                      onClick={() =>
                        setActiveNoteId((prev) => (prev === 1 ? APPLE_HIG_NOTES.length : prev - 1))
                      }
                      className="px-3 py-1 rounded-lg bg-white/[0.07] hover:bg-white/[0.12] text-[12px] text-white/85"
                    >
                      Previous
                    </button>
                    <button
                      onClick={() =>
                        setActiveNoteId((prev) => (prev === APPLE_HIG_NOTES.length ? 1 : prev + 1))
                      }
                      className="px-3 py-1 rounded-lg bg-[#0A84FF] text-white font-medium text-[12px]"
                    >
                      Next Note
                    </button>
                  </div>
                </div>
              </div>
            </div>
          )}
        </div>
        )}

        {/* ===================================================================
            3. ULTRA-CLEAN 24px macOS BOTTOM STATUS BAR
        =================================================================== */}
        <footer className="h-6 bg-[#13151B] border-t border-white/[0.06] px-3.5 flex items-center justify-between text-[11px] text-white/45 shrink-0">
          <div className="flex items-center gap-2">
            <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
            <span>Remotes fetched · Just now</span>
          </div>

          <div className="font-mono text-[10.5px] text-white/45">
            TruGit 0.2.39 (41) · Up to date
          </div>
        </footer>
      </div>

      {/* =====================================================================
          macOS QUICK LOOK UNIFIED DIFF SHEET
      ===================================================================== */}
      {previewFile && (
        <div
          onClick={() => setPreviewFile(null)}
          className="fixed inset-0 bg-black/60 backdrop-blur-xs z-40 flex items-center justify-center p-6"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-3xl bg-[#16181F]/95 backdrop-blur-2xl border border-white/[0.14] rounded-2xl shadow-[0_32px_90px_rgba(0,0,0,0.85)] overflow-hidden flex flex-col max-h-[80vh]"
          >
            {/* Quick Look Sheet Header */}
            <div className="px-4 py-3 bg-white/[0.03] border-b border-white/[0.08] flex items-center justify-between gap-3">
              <div className="flex items-center gap-2.5 min-w-0">
                {getFileIcon(previewFile.path)}
                <span className="font-mono text-[12.5px] text-white font-medium truncate">
                  {previewFile.path}
                </span>
                <span className="px-2 py-0.5 rounded-md text-[10.5px] font-mono bg-emerald-500/15 text-emerald-400 shrink-0">
                  +{previewFile.additions || 20}
                </span>
              </div>

              <div className="flex items-center gap-2 shrink-0">
                <button
                  onClick={() => triggerToast(`Copied ${previewFile.path}`)}
                  className="px-2.5 py-1 rounded-lg bg-white/[0.06] hover:bg-white/[0.11] text-[11.5px] text-white/80 flex items-center gap-1.5 transition-colors"
                >
                  <Copy className="w-3.5 h-3.5" strokeWidth={1.6} />
                  <span>Copy Path</span>
                </button>
                <button
                  onClick={() => setPreviewFile(null)}
                  className="p-1.5 rounded-lg text-white/50 hover:text-white hover:bg-white/[0.08]"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
            </div>

            {/* Unified Diff Content */}
            <div className="flex-1 overflow-auto bg-[#0E1014] p-4 font-mono text-[12px] leading-relaxed">
              {previewFile.binary ? (
                <div className="py-16 text-center space-y-2">
                  <Layers className="w-9 h-9 text-indigo-400 mx-auto opacity-85" strokeWidth={1.5} />
                  <div className="text-white font-sans font-medium text-[14px]">
                    {previewFile.path.split('/').pop()}
                  </div>
                  <div className="text-white/45 font-sans text-[12px]">
                    Binary asset added in commit {selectedCommit.sha}
                  </div>
                </div>
              ) : (
                <div className="rounded-xl border border-white/[0.07] overflow-hidden">
                  <div className="bg-white/[0.04] px-3 py-1.5 text-[11px] text-sky-300 border-b border-white/[0.06]">
                    @@ -0,0 +1,{SAMPLE_DIFF_LINES.length} @@
                  </div>
                  <div className="divide-y divide-white/[0.02]">
                    {SAMPLE_DIFF_LINES.map((line) => (
                      <div
                        key={line.newNum}
                        className="grid grid-cols-[44px_24px_1fr] bg-emerald-500/[0.06] hover:bg-emerald-500/[0.1] transition-colors"
                      >
                        <span className="px-2 py-0.5 text-right text-emerald-500/70 select-none border-r border-white/[0.05]">
                          {line.newNum}
                        </span>
                        <span className="text-center py-0.5 text-emerald-400 font-bold select-none">+</span>
                        <pre className="py-0.5 pr-4 text-emerald-100 whitespace-pre overflow-x-auto">
                          {line.content}
                        </pre>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {/* =====================================================================
          macOS SPOTLIGHT COMMAND PALETTE (⌘K)
      ===================================================================== */}
      {showCommandPalette && (
        <div
          onClick={() => setShowCommandPalette(false)}
          className="fixed inset-0 bg-black/55 backdrop-blur-xs z-50 flex items-start justify-center pt-24 p-4"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-lg bg-[#1A1D25]/95 backdrop-blur-2xl border border-white/[0.15] rounded-2xl shadow-[0_30px_90px_rgba(0,0,0,0.85)] overflow-hidden"
          >
            <div className="flex items-center gap-3 px-4 py-3.5 border-b border-white/[0.08]">
              <Search className="w-4 h-4 text-white/45" strokeWidth={1.75} />
              <input
                type="text"
                autoFocus
                value={commitSearch}
                onChange={(e) => setCommitSearch(e.target.value)}
                placeholder="Search commits, branches, or run a Git command..."
                className="flex-1 bg-transparent text-[14px] text-white placeholder-white/40 focus:outline-none"
              />
              <kbd className="font-mono text-[10px] px-1.5 py-0.5 rounded bg-white/[0.08] text-white/60">
                ESC
              </kbd>
            </div>
            <div className="p-2 space-y-0.5 text-[12.5px]">
              {[
                { label: 'Open TruGit Settings…', shortcut: '⌘,', icon: Settings },
                { label: 'Publish feature/mobile-production-qa-process', shortcut: '⌘P', icon: ArrowUp },
                { label: 'Fetch All Remotes', shortcut: '⇧⌘F', icon: RefreshCw },
                { label: 'Amend HEAD Commit Message ("UPdates")', shortcut: '⌘E', icon: Edit3 },
                { label: 'Toggle Source List Sidebar', shortcut: '⌘\\', icon: PanelLeft },
                { label: 'Open Terminal in Workspace', shortcut: '⌘T', icon: Terminal },
              ].map((cmd) => (
                <button
                  key={cmd.label}
                  onClick={() => {
                    setShowCommandPalette(false);
                    if (cmd.label.includes('Settings')) {
                      setShowSettingsWindow(true);
                    } else if (cmd.label.includes('Amend')) {
                      setDraftMessage(headMessage);
                      setIsEditingMessage(true);
                    } else if (cmd.label.includes('Sidebar')) {
                      setSidebarCollapsed((p) => !p);
                    } else {
                      triggerToast(cmd.label);
                    }
                  }}
                  className="w-full flex items-center justify-between px-3 py-2 rounded-xl text-white/85 hover:bg-[#0A84FF] hover:text-white transition-colors group"
                >
                  <span className="flex items-center gap-2.5">
                    <cmd.icon className="w-3.5 h-3.5 text-white/50 group-hover:text-white" strokeWidth={1.6} />
                    <span>{cmd.label}</span>
                  </span>
                  <kbd className="font-mono text-[10.5px] text-white/45 group-hover:text-white/90">
                    {cmd.shortcut}
                  </kbd>
                </button>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* =====================================================================
          NATIVE macOS SEQUOIA/TAHOE SETTINGS WINDOW (⌘,)
      ===================================================================== */}
      {showSettingsWindow && (
        <div
          onClick={() => setShowSettingsWindow(false)}
          className="fixed inset-0 bg-black/55 backdrop-blur-xs z-50 flex items-center justify-center p-4"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-[680px] h-[500px] bg-[#16181F]/95 backdrop-blur-2xl border border-white/[0.14] rounded-2xl shadow-[0_32px_90px_rgba(0,0,0,0.88)] overflow-hidden flex flex-col"
          >
            {/* Unified macOS Settings Titlebar with Toolbar Tabs */}
            <div className="bg-white/[0.025] border-b border-white/[0.07] px-4 pt-3 pb-2.5 flex flex-col gap-2.5 shrink-0">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <button
                    onClick={() => setShowSettingsWindow(false)}
                    className="w-3 h-3 rounded-full bg-[#FF5F57] ring-1 ring-black/30 hover:brightness-110 transition-all"
                    title="Close Settings"
                  />
                  <span className="w-3 h-3 rounded-full bg-[#FEBC2E] ring-1 ring-black/30" />
                  <span className="w-3 h-3 rounded-full bg-[#28C840] ring-1 ring-black/30" />
                </div>

                <span className="text-[12.5px] font-semibold text-white/90 tracking-tight">
                  TruGit Settings
                </span>

                <kbd className="font-mono text-[10px] px-1.5 py-0.5 rounded bg-white/[0.06] text-white/45">
                  ⌘,
                </kbd>
              </div>

              {/* Centered Apple macOS Settings Toolbar Icon Tabs */}
              <div className="flex items-center justify-center gap-1.5">
                {[
                  { id: 'general', label: 'General', icon: Settings },
                  { id: 'git', label: 'Git & Commits', icon: GitCommit },
                  { id: 'accounts', label: 'Accounts', icon: Globe },
                  { id: 'appearance', label: 'Appearance', icon: Sparkles },
                  { id: 'shortcuts', label: 'Shortcuts', icon: Command },
                ].map((tab) => {
                  const Icon = tab.icon;
                  const active = settingsTab === tab.id;
                  return (
                    <button
                      key={tab.id}
                      onClick={() => setSettingsTab(tab.id)}
                      className={`flex flex-col items-center gap-1 px-3.5 py-1.5 rounded-xl text-[11px] font-medium transition-all ${
                        active
                          ? 'bg-white/[0.11] text-white shadow-[inset_0_1px_0_rgba(255,255,255,0.08)]'
                          : 'text-white/50 hover:text-white/85 hover:bg-white/[0.04]'
                      }`}
                    >
                      <Icon
                        className={`w-4 h-4 ${active ? 'text-[#64B5FF]' : 'text-white/45'}`}
                        strokeWidth={1.6}
                      />
                      <span>{tab.label}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Settings Content Body (Apple System Settings Grouped Inset Cards) */}
            <div className="flex-1 overflow-y-auto p-5 space-y-4">
              {settingsTab === 'general' && (
                <>
                  <div className="space-y-1.5">
                    <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                      Workspace & External Apps
                    </div>
                    <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.06] text-[12.5px]">
                      <div className="px-3.5 py-2.5 flex items-center justify-between">
                        <div>
                          <div className="text-white/90 font-medium">External Code Editor</div>
                          <div className="text-[11px] text-white/45">
                            Used when opening files or worktrees from TruGit
                          </div>
                        </div>
                        <select
                          value={settingsState.defaultEditor}
                          onChange={(e) =>
                            setSettingsState((s) => ({ ...s, defaultEditor: e.target.value }))
                          }
                          className="bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                        >
                          <option value="Cursor" className="bg-[#1C1F26]">Cursor</option>
                          <option value="VS Code" className="bg-[#1C1F26]">Visual Studio Code</option>
                          <option value="Xcode" className="bg-[#1C1F26]">Xcode</option>
                          <option value="Zed" className="bg-[#1C1F26]">Zed</option>
                        </select>
                      </div>

                      <div className="px-3.5 py-2.5 flex items-center justify-between">
                        <div>
                          <div className="text-white/90 font-medium">Default Terminal</div>
                          <div className="text-[11px] text-white/45">
                            Launched by the toolbar Terminal action (⌘T)
                          </div>
                        </div>
                        <select
                          value={settingsState.defaultTerminal}
                          onChange={(e) =>
                            setSettingsState((s) => ({ ...s, defaultTerminal: e.target.value }))
                          }
                          className="bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                        >
                          <option value="Ghostty" className="bg-[#1C1F26]">Ghostty</option>
                          <option value="iTerm2" className="bg-[#1C1F26]">iTerm2</option>
                          <option value="Terminal.app" className="bg-[#1C1F26]">Terminal.app</option>
                          <option value="Warp" className="bg-[#1C1F26]">Warp</option>
                        </select>
                      </div>

                      <div className="px-3.5 py-2.5 flex items-center justify-between">
                        <div>
                          <div className="text-white/90 font-medium">Background Fetch Cadence</div>
                          <div className="text-[11px] text-white/45">
                            Automatically sync remote refs in active repositories
                          </div>
                        </div>
                        <select
                          value={settingsState.autoFetchInterval}
                          onChange={(e) =>
                            setSettingsState((s) => ({ ...s, autoFetchInterval: e.target.value }))
                          }
                          className="bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                        >
                          <option value="1m" className="bg-[#1C1F26]">Every 1 minute</option>
                          <option value="5m" className="bg-[#1C1F26]">Every 5 minutes</option>
                          <option value="15m" className="bg-[#1C1F26]">Every 15 minutes</option>
                          <option value="manual" className="bg-[#1C1F26]">Manual only</option>
                        </select>
                      </div>
                    </div>
                  </div>

                  <div className="space-y-1.5">
                    <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                      Safety & Prompts
                    </div>
                    <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] px-3.5 py-2.5 flex items-center justify-between text-[12.5px]">
                      <div>
                        <div className="text-white/90 font-medium">Confirm Force Push with Lease</div>
                        <div className="text-[11px] text-white/45">
                          Show a confirmation sheet before rewriting remote branch history
                        </div>
                      </div>
                      <button
                        onClick={() =>
                          setSettingsState((s) => ({
                            ...s,
                            confirmForcePush: !s.confirmForcePush,
                          }))
                        }
                        className={`w-10 h-6 rounded-full p-0.5 transition-colors ${
                          settingsState.confirmForcePush ? 'bg-[#30D158]' : 'bg-white/15'
                        }`}
                      >
                        <div
                          className={`w-5 h-5 rounded-full bg-white shadow-sm transition-transform ${
                            settingsState.confirmForcePush ? 'translate-x-4' : 'translate-x-0'
                          }`}
                        />
                      </button>
                    </div>
                  </div>
                </>
              )}

              {settingsTab === 'git' && (
                <div className="space-y-4">
                  <div className="space-y-1.5">
                    <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                      Author Identity (~/.gitconfig)
                    </div>
                    <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.06] text-[12.5px]">
                      <div className="px-3.5 py-2.5 flex items-center justify-between gap-4">
                        <span className="text-white/85 font-medium">Full Name</span>
                        <input
                          type="text"
                          value={settingsState.gitUserName}
                          onChange={(e) =>
                            setSettingsState((s) => ({ ...s, gitUserName: e.target.value }))
                          }
                          className="w-60 bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                        />
                      </div>
                      <div className="px-3.5 py-2.5 flex items-center justify-between gap-4">
                        <span className="text-white/85 font-medium">Email Address</span>
                        <input
                          type="email"
                          value={settingsState.gitUserEmail}
                          onChange={(e) =>
                            setSettingsState((s) => ({ ...s, gitUserEmail: e.target.value }))
                          }
                          className="w-60 bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 font-mono text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                        />
                      </div>
                    </div>
                  </div>

                  <div className="space-y-1.5">
                    <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                      Signing & Sync Behavior
                    </div>
                    <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.06] text-[12.5px]">
                      <div className="px-3.5 py-2.5 flex items-center justify-between">
                        <div>
                          <div className="text-white/90 font-medium">Sign Commits with SSH / GPG</div>
                          <div className="font-mono text-[11px] text-white/45">
                            Key ID: {settingsState.gpgKeyId}
                          </div>
                        </div>
                        <button
                          onClick={() =>
                            setSettingsState((s) => ({
                              ...s,
                              signCommitsGpg: !s.signCommitsGpg,
                            }))
                          }
                          className={`w-10 h-6 rounded-full p-0.5 transition-colors ${
                            settingsState.signCommitsGpg ? 'bg-[#30D158]' : 'bg-white/15'
                          }`}
                        >
                          <div
                            className={`w-5 h-5 rounded-full bg-white shadow-sm transition-transform ${
                              settingsState.signCommitsGpg ? 'translate-x-4' : 'translate-x-0'
                            }`}
                          />
                        </button>
                      </div>

                      <div className="px-3.5 py-2.5 flex items-center justify-between">
                        <div>
                          <div className="text-white/90 font-medium">Prune Remote-Tracking Branches</div>
                          <div className="text-[11px] text-white/45">
                            Automatically pass --prune when fetching remotes
                          </div>
                        </div>
                        <button
                          onClick={() =>
                            setSettingsState((s) => ({
                              ...s,
                              autoPruneOnFetch: !s.autoPruneOnFetch,
                            }))
                          }
                          className={`w-10 h-6 rounded-full p-0.5 transition-colors ${
                            settingsState.autoPruneOnFetch ? 'bg-[#30D158]' : 'bg-white/15'
                          }`}
                        >
                          <div
                            className={`w-5 h-5 rounded-full bg-white shadow-sm transition-transform ${
                              settingsState.autoPruneOnFetch ? 'translate-x-4' : 'translate-x-0'
                            }`}
                          />
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              )}

              {settingsTab === 'accounts' && (
                <div className="space-y-3">
                  <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    Connected Git Providers
                  </div>
                  <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.06]">
                    <div className="p-3.5 flex items-center justify-between">
                      <div className="flex items-center gap-3">
                        <div className="w-9 h-9 rounded-xl bg-white/[0.08] flex items-center justify-center font-semibold text-[13px] text-white">
                          JD
                        </div>
                        <div>
                          <div className="flex items-center gap-2">
                            <span className="text-[13px] font-semibold text-white">Jdrew001</span>
                            <span className="inline-flex items-center gap-1 text-[11px] text-emerald-400">
                              <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                              Connected
                            </span>
                          </div>
                          <div className="text-[11.5px] text-white/45">
                            GitHub.com · SSH & Pull Request scopes active
                          </div>
                        </div>
                      </div>
                      <button
                        onClick={() => triggerToast('Refreshed GitHub OAuth token')}
                        className="px-2.5 py-1 rounded-lg bg-white/[0.06] hover:bg-white/[0.11] text-[11.5px] text-white/80 transition-colors"
                      >
                        Re-verify
                      </button>
                    </div>
                  </div>
                </div>
              )}

              {settingsTab === 'appearance' && (
                <div className="space-y-3">
                  <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    Code Diff & Window Vibrancy
                  </div>
                  <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.06] text-[12.5px]">
                    <div className="px-3.5 py-2.5 flex items-center justify-between">
                      <span className="text-white/90 font-medium">Default Diff Layout</span>
                      <div className="grid grid-cols-2 bg-black/35 p-0.5 rounded-[7px] border border-white/[0.06]">
                        {['split', 'unified'].map((mode) => (
                          <button
                            key={mode}
                            onClick={() => {
                              setSettingsState((s) => ({ ...s, defaultDiffView: mode }));
                              setCommitDiffMode(mode);
                            }}
                            className={`px-3 py-0.5 rounded-[5px] text-[11.5px] capitalize transition-colors ${
                              settingsState.defaultDiffView === mode
                                ? 'bg-white/[0.13] text-white'
                                : 'text-white/50 hover:text-white/80'
                            }`}
                          >
                            {mode}
                          </button>
                        ))}
                      </div>
                    </div>

                    <div className="px-3.5 py-2.5 flex items-center justify-between">
                      <span className="text-white/90 font-medium">Monospace Font</span>
                      <select
                        value={settingsState.fontFamily}
                        onChange={(e) =>
                          setSettingsState((s) => ({ ...s, fontFamily: e.target.value }))
                        }
                        className="bg-black/35 border border-white/[0.1] rounded-lg px-2.5 py-1 font-mono text-[12px] text-white focus:outline-none focus:border-[#0A84FF]"
                      >
                        <option value="SF Mono" className="bg-[#1C1F26]">SF Mono</option>
                        <option value="JetBrains Mono" className="bg-[#1C1F26]">JetBrains Mono</option>
                        <option value="Menlo" className="bg-[#1C1F26]">Menlo</option>
                      </select>
                    </div>
                  </div>
                </div>
              )}

              {settingsTab === 'shortcuts' && (
                <div className="space-y-1.5">
                  <div className="px-1 text-[10.5px] font-semibold uppercase tracking-[0.06em] text-white/40">
                    macOS Keyboard Shortcuts
                  </div>
                  <div className="rounded-xl bg-white/[0.03] border border-white/[0.06] divide-y divide-white/[0.05] text-[12.5px]">
                    {[
                      { action: 'Quick Open / Command Palette', keys: '⌘ K' },
                      { action: 'Open TruGit Settings', keys: '⌘ ,' },
                      { action: 'Toggle Source List Sidebar', keys: '⌘ \\' },
                      { action: 'Filter Branches or Pull Requests', keys: '⌘ F' },
                      { action: 'Fetch All Remotes', keys: '⇧ ⌘ F' },
                      { action: 'Push Current Branch', keys: '⌘ P' },
                      { action: 'Amend Last Commit', keys: '⌘ E' },
                    ].map((sc) => (
                      <div key={sc.action} className="px-3.5 py-2 flex items-center justify-between">
                        <span className="text-white/80">{sc.action}</span>
                        <kbd className="font-mono text-[11px] px-2 py-0.5 rounded bg-white/[0.06] border border-white/[0.08] text-white/75">
                          {sc.keys}
                        </kbd>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>

            {/* Settings Footer */}
            <div className="px-4 py-2.5 bg-white/[0.02] border-t border-white/[0.06] flex items-center justify-between">
              <span className="text-[11px] text-white/40">
                Changes are saved automatically to ~/.trugit/config.json
              </span>
              <button
                onClick={() => {
                  setShowSettingsWindow(false);
                  triggerToast('Saved TruGit settings');
                }}
                className="px-3.5 py-1 rounded-full bg-[#0A84FF] hover:bg-[#1E8FFF] text-white text-[12px] font-medium transition-colors"
              >
                Done
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function RotateCcwIcon() {
  return <RefreshCw className="w-3.5 h-3.5 text-white/55 group-hover:text-white -scale-x-100" strokeWidth={1.6} />;
}