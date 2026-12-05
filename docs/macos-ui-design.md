# DailyReport macOS UI refinement

Design reference: [apple-design-skill](https://github.com/dickwu/apple-design-skill), revision `f3379aca`.

## Design direction
A quiet daily-work notebook. The month calendar is the signature element: each day is a readable note tile; completed reports use a checkmark, not color alone. Editors and historical reports prioritize text over ornament.

- Compact titlebar: native window controls, 12pt leading inset, three 30pt navigation targets with 6pt gaps, 14pt separation before the 13pt semibold page title, and 8pt trailing inset. Hide only the enclosing shared glass background; no second titlebar.
- Regular width: preserve the native split-view sidebar container; replace List row backgrounds with the same selection surface used by the compact titlebar. Sidebar rows are 34pt high, spaced 6pt apart, inset 10pt horizontally. Menu bar also exposes all three destinations.
- Semantic palette: window background, control background, text background, primary/secondary labels, separator and system accent. No fixed RGB colors; actual contrast depends on the system appearance.
- Typography: platform body, headline and title styles; tabular dates, clear hierarchy.
- Content: 4pt calendar gaps, 7pt control corners, 10pt panel corners, 12/24pt compact/regular page insets. No glass effects on content. Preserve native text selection, existing appearance preference, gestures and report behavior.
- Navigation highlight only: a persistent rounded selection surface slides vertically in the sidebar or horizontally in the compact titlebar (220ms, no extra bounce). Respect Reduce Motion; page content and save/navigation state are not animated. No new dependencies or database changes.

## References applied
- `accessibility.md › Mobility`: spacing and hit targets.
- `layout.md › Adaptability`: same features across widths.
- `typography.md › Using system fonts`: standard text styles.
- `color.md › System colors`, `dark-mode.md › Dark Mode colors`: semantic palette.
- `toolbars.md › Best practices / Titles`: avoid overcrowding and clarify location.
- `sidebars.md › Platform considerations`: adapt navigation to window width.
- `search-fields.md › Best practices`: explain search scope.
- `lists-and-tables.md › Content`: readable rows.
- `liquid-glass.md › The two layers`: keep content separate from functional chrome.
- `designing-for-macos.md › Best practices`: menu bar access.

- `motion.md › Providing feedback`: brief and precise feedback, optional motion.

## Verification
Review 350, 660, 779, 780 and 1180pt widths; light/dark, increased contrast, reduced transparency; toolbar controls must not clip; verify hover, keyboard focus, navigation, date selection, calendar search, project filtering, editor, history copy and settings. Run swift build, swift test and package script on macOS. Source changes alone do not establish rendered contrast or visual acceptance.
