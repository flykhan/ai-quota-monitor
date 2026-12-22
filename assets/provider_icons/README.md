# Provider logos

The SVG files in this folder are named after provider ids (`<provider id>.svg`)
and are used by `lib/ui/widgets/provider_badge.dart` in this fork.

This fork ships logos for:

- `aliyun-token-plan.svg` (Alibaba Bailian Token Plan)
- `deepseek.svg`
- `longcat.svg`
- `minimax-plan.svg`
- `moonshot.svg` (Kimi / Moonshot)
- `openrouter.svg`

`volc-ark-plan` has no bundled logo and uses the initial-letter fallback
(`providerIconFallbackIds` in `provider_badge.dart`).

## Source

Copied unmodified from the CodexBar repository (`Sources/CodexBar/Resources/`,
MIT License, Copyright (c) 2026 Peter Steinberger): see
<https://github.com/steipete/CodexBar>. The full MIT text is in `NOTICE.md`.

All logos are single-colour silhouettes and are recoloured at runtime
(`providerColoredIconIds` is empty in `provider_badge.dart`).

## Trademarks

The logos are trademarks of their respective owners. They are used only to
identify the corresponding services in this app. They do not imply endorsement
by, or affiliation with, those owners.
