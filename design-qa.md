# TruGit native redesign QA

The reference was the updated TruGit canvas in Safari. The editable preview supplied the rendered reference, and the local TSX export supplied the earlier markup and layout details.

The native comparison used the isolated TruGit E2E build and disposable repositories. Safari and the 1340 × 800 point app window produced 2× captures, at 3716 × 2410 and 2680 × 1600 pixels respectively. The Safari capture includes browser chrome and a larger viewport. Visual judgments use corresponding toolbar, dropdown, graph, and resolver regions at their native density. Repository names, active Git operations, file counts, and commit authors differ between the reference and the fixtures.

## Findings and fixes

| Priority | Finding | Fix and verification |
| --- | --- | --- |
| P1 | The repository switcher used a narrow native popover and the Actions menu used standard menu presentation. Opening the switcher could leave keyboard focus in the source list. | The switcher now uses the canvas’s 460-point two-column layout with a pinned-group rail and live repository search. The Actions card is 248 points with left-hand flyouts and grouped rows. A rerun opened the switcher from a focused reference filter, typed into the switcher, and opened the matching repository. A Branch Actions flyout opened the real branch-creation dialog. |
| P1 | The earlier native build lacked the dedicated multi-file conflict workspace. | The resolver now opens from the toolbar, workspace, or Command Palette. It shows actual conflicted paths and progress with Hunks, Split, and Merged views. Two files were resolved and staged through the native UI, Continue unlocked after both files were staged, and Git confirmed a two-parent merge commit and a clean worktree. |
| P2 | The initial build placed an empty titlebar row above the full toolbar. | The integration brings the toolbar into the native titlebar, reserves the system window controls’ area, and leaves the native traffic lights and window dragging available. The later app capture shows one window toolbar row. |
| P2 | Commit subjects and Actions labels looked heavier than the canvas. Narrow saved columns clipped even short branch names and dates. | Safari Web Inspector showed 12.5 px, weight 400, normal tracking, and 18.75 px line height for the Actions label. The native panel now uses regular 12.5-point system text and a 29-point row with a 2-point gap. History uses regular 12.5-point subjects, 11.5-point authors, 11-point monospaced numeric dates, and 10.5-point tracked headers. The refined graph capture showed `main` and complete numeric dates in the previously cramped layout. |
| P2 | The command palette initially accepted only predefined commands. | The Spotlight-style panel now searches real commits, branches, tags, and commands. The native check found a real commit by message and opened its inspector. |

## Fidelity review

- **Typography and spacing.** Compared the Actions text hierarchy and row spacing using the rendered captures and Safari’s computed values. Compact metadata, file paths, code, and dates use monospaced type. The native graph keeps adjustable columns and saved user widths.
- **Color and surfaces.** Compared graphite window and panel fills, low-contrast borders, selected rows, focus highlights, and green addition and amber conflict indicators. Native button and system control rendering can vary by macOS version and accessibility settings.
- **Icons and image quality.** The compared panels use live SF Symbols and native graph drawing. Personal avatars and repository data come from TruGit’s existing data. The fixture uses initials and the reference uses different authors. At 2× the graph and text remain sharp.
- **Copy and state.** The Actions menu reflects real permissions, remotes, and the current Git operation. The resolver reports actual unresolved files and keeps Save and Stage separate from Continue. Checked native filtering, branch flyouts, split and unified diff selection, staging one selected file, merge-commit Quick Look, and the resolver’s transition from two unresolved files to a completed merge.
- **Coverage.** The desktop captures compared dark appearance. Exact full-window pixel parity, a live GitHub review, and all zoom and accessibility combinations were outside the rendered checks.

## Earlier graph-label design review

# TruGit workspace review

Compared the supplied wide GitKraken workspace and branch-label crop with native TruGit windows showing a selected merge in a local test repository.

| Area | Observed result |
| --- | --- |
| Branch labels | The first build displayed a horizontal scrollbar under two labels. The revised build fits labels on one line and opens a native menu when space runs out. With four refs at one commit, the row displayed the current branch and +3. Selecting Show Label in Graph moved another branch into the visible position. |
| Toolbar | The first render hid the current repository and branch names. The revised selectors display both values beneath their captions. |
| Layout | At laptop and ultrawide widths, the graph columns line up with the commit records. The right inspector scales with the window and supports manual resizing. |
| Commit inspection | Path and Tree views show changed files. View all files exposes unchanged paths. Selecting an unchanged Swift file displayed its historical contents inline. |
| Git controls | Temporary repositories with a local bare remote exercised branch switching, stash, pop, push and fast-forward pull. Undo and Redo apply to a branch switch. |

The test repository has fewer commits and references than the screenshot. Hosted account, team, and issue panels are outside this local Git workspace.

## Graph label hover

Compared the supplied branch hover crop with a native TruGit window using the same current branch name and a remote release branch. The expanded badge starts at the compact label’s top-left corner. Two references occupy two 24-point rows. The checkmark, full branch name, and repository-type icon fit on one line. TruGit retains the remote prefix so the destination is visible.

Tested hover on a label, the overflow count, and the corresponding graph node. Moving away collapsed the stack without changing graph selection. Hit testing resolved the expanded local and remote rows separately. A second fixture with 19 references showed a scrollable stack.

Prior graph-label review passed.

An AppKit integration check opened the stack on the first hover event. It dragged the second local branch out of one stack and delivered the drop to the second branch in another. The check drove the native drag callbacks in-process and verified that Branch Actions offered merge into the destination and rebase onto the destination.

## Final native verification

Xcode compiled the final SwiftUI and AppKit sources and ran five focused macOS UI tests with zero failures.

- Selected incoming conflict lines, staged the exact incoming bytes, and created a two-parent merge commit.
- Clicked the painted Both choice at 125% and verified the combined bytes in the Git index.
- Opened the anchored review popover and checked that approval went to the reviewed commit in the isolated GitHub fixture.
- Exercised the zoom controls from 75% to 175% and reset with the keyboard.
- Opened Changes by keyboard through the Command Palette at 125%, selected a painted file row, and verified that only that file staged and unstaged.

The standard native titlebar controls, resizable columns, and confirmation dialogs follow system behavior. The review comparison uses the real content and available commands of each repository. Visual coverage is limited to the rendered desktop states described above.

## Breadcrumb and modal refinement

The supplied 994 × 114 pixel crop and live Safari canvas show a group chip, repository name, slash, monospaced branch, and trailing chevron in a single button. The native comparison uses a disposable `app` repository on `mobile-production-qa` in the `Kingdom Flow` group. The leading icon was removed at the user's request. Branch switching and tab organization are available in the chooser. The management strip supports close, grouping, renaming, collapsing, and drag ordering.

| Priority | Finding | Fix |
| --- | --- | --- |
| P2 | The first native breadcrumb had a large gap between `app` and the slash due to flexible label frames. | Size each label to its text, cap long labels, and keep the entire painted control clickable. |
| P2 | Native Quick Look used a 470-point sheet, an edge-to-edge diff, and an icon-only copy button. The Safari canvas used a 768-point surface with an inset diff and a visible Copy Path label. | Set the sheet to 768 points wide, add the inset and border, and show the copy label. |

The shared modal surface uses a 14-point radius, graphite fill, subtle border, 15-point semibold headings, and 12.5-point body text. Branch naming, alias editing, and group naming share their field spacing and footer. Destructive confirmations have a labeled action and a separate Cancel control. Quick Look uses monospaced paths and diff text, semantic change colors, and native symbol icons. The real Git diff supplies the rows and hunk counts, so line content and modal height differ from the canvas sample. macOS supplies sheet placement and the system file chooser. The hosted review is anchored to its toolbar action.

Native UI tests clicked the branch portion of the breadcrumb to open the chooser, edited an alias, and renamed, collapsed, and ungrouped a repository group. They also exercised clone and initialize, tag deletion cancellation, unstaged-change discard, pull request closure, merge abort, and force-push lease protection against a stale remote tip. The remotes and hosted requests were local fixtures.

The initial branch test found that clicking the Actions disclosure could activate New Branch directly after the submenu appeared. The flyout now sits beside the menu in its own view, keeping the disclosure's frame stable. The rerun opened the submenu, verified duplicate-name protection, then created and checked out a valid new branch.

Compared the revised 3736 × 2410 pixel native window and 1536 × 980 pixel Quick Look sheet against the 3716 × 2410 Safari capture at 2×. The breadcrumb showed the matching group, repository, and branch in a compact line with a neutral group chip, muted monospaced branch, and no leading icon. The chooser focused its search field on click and on ⌥⌘P. The revised Quick Look matched the 768-point reference width, the inset dark diff, and the labeled copy control. Native Quick Look also exposes the selected diff layout, wrapping, and Git comparison metadata. Visual verification covered the dark desktop breadcrumb, chooser, a naming form, and Quick Look.

final result: passed
