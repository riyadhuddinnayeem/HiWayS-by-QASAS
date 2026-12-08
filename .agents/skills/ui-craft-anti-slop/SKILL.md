---
name: ui-craft-anti-slop
description: >-
  High-craft UI/UX and anti-AI-slop design standards for HiWayS-by-QASAS web
  (React 19, Tailwind v4, Leaflet) and mobile (Flutter hiways_theme) interfaces,
  dashboards, booking flows, and maps.
---

# UI Craft & Anti-AI-Slop Standard

Build interfaces that look designed by a senior product designer—not auto-generated AI templates.

## 1. Anti-AI-Slop Ban List (Strictly Avoid)
- No default purple/indigo/cyan neon gradients, glowing orbs, or gratuitous glassmorphism blur on dark cards.
- No repetitive 3-column "icon-in-a-colored-circle + title + 2 lines" feature card grids stacked endlessly.
- No "badge soup" (dozens of rounded pill tags competing for attention), fake social proof stats, or generic buzzword copy ("Supercharge your workflow", "Unlock the power of AI").
- No cramped layouts, inconsistent border radii, or mixing random shadow depths on the same screen.

## 2. HiWayS Design System & Visual Discipline
- **Match Existing Brand First:** Inspect `experiments/website/v1/frontend/src/index.css`, `components/ui.jsx`, and `experiments/mobile/v1/hiways_core/lib/theme/hiways_theme.dart` before styling. Extend HiWayS's existing `moss` design tokens and layout shells rather than inventing conflicting styles.
- **Color Discipline (60-30-10):** Neutral, readable surfaces (high text contrast >= 4.5:1) + subtle hairline borders + **one** intentional primary `moss` brand accent + semantic status colors only (success/warn/error for ride status, SOS, verification).
- **Typography, Bilingual EN/বাংলা & Numbers:** Clear scale contrast between display headings, section headers, and body text (15–16px comfortable reading, 1.5–1.6 line-height). Always use tabular numerals (`tabular-nums` / `FontFeature.tabularFigures()`) for BDT (৳) fares, seat counts, distances, ETAs, and admin finance tables. Ensure Bangla labels do not clip or wrap awkwardly on narrow mobile widths.
- **Spatial Rhythm & Maps:** Use an intentional 4px/8px spacing grid, generous whitespace around focal points, and clear hierarchy on map-first screens (`BdMap`, `RouteMap`, `hiways_map.dart`) so bottom sheets and controls never obscure primary route info.
- **Purposeful Motion:** Subtle, fast micro-transitions (150–200ms `ease-out`) on interactive controls only—never sluggish entrance animations that delay booking or driver actions.

## 3. Production UX Completeness
Every web page or Flutter screen MUST handle all 5 states cleanly:
1. **Default / Populated** (clear visual hierarchy, single primary CTA per view).
2. **Loading** (layout-matched skeletons or subtle inline spinners—no layout shift).
3. **Empty** (helpful explanation + clear next action, never a blank box).
4. **Error** (actionable human message + retry path, offline-aware for highway drops).
5. **Interactive Feedback** (distinct hover, active, disabled, and `focus-visible` keyboard rings on web; clear touch targets >= 48dp on mobile).

## 4. Accessibility, Responsiveness & Visual Verification
- Web: semantic HTML (`main`, `nav`, `button` vs `a`, proper `label`/`aria-*`), full keyboard navigation, verified at both **mobile (~375px)** and **desktop (~1440px)** with zero horizontal overflow.
- For major UI builds or visual fixes, inspect the rendered app in a browser/DevTools preview (or emulator screenshot for Flutter) to confirm spacing, alignment, contrast, and console cleanliness before reporting done.
