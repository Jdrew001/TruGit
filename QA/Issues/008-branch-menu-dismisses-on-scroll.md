# 008 · Branch context menu disappears on a small scroll

### Reproduction

1. Right-click a branch label in the commit graph, leaving the pointer over the label.
2. Scroll slightly over the original label while the menu is visible.

### Expected result

The menu stays open and the branch stays in place. Scrolling inside a long menu still works. Clicking outside or pressing Escape closes the menu.

### Observed result

On `3df9c35` at 125% zoom, the native UI test found Copy Branch Name immediately after the right-click. A single scroll with a vertical delta of 1 over the label dismissed the menu. The same check failed on the sidebar. The menu presenter handled scroll events over the source window as outside clicks.

### Regression coverage

[HistoryTests](../../Tests/E2E/History/HistoryTests.swift) checks that Copy Branch Name remains usable and copies the intended branch without changing the checkout.

```sh
xcodebuild test -scheme 'TruGit E2E' -destination 'platform=macOS' -parallel-testing-enabled NO -only-testing:TruGitUITests/HistoryTests/testBranchMenuSurvivesScrollAtSource
```
