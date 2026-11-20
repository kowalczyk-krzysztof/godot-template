# Feedback recipes

Per-channel tuning for the bundles in the body: trauma shake, easing curves,
and the rest of the feedback menu. Start from the worked melee-hit example,
then adjust one channel at a time.

## 1. Trauma shake tuning

Track one `trauma` value in `[0, 1]`. Events add to it; it decays linearly
each real second; the visible shake is `trauma^2`, so light hits barely move
and heavy hits punch, and the shake always ends on its own.

Starting points: `max_offset` around `(12..16, 8..10)` px, decay around
`1.0..1.5` trauma per second, per-hit trauma around `0.2` for taps and `0.8`
for heavy impacts. Shake decay and readout run on real time so a hit-stop
never freezes the camera off-centre.

## 2. Easing guide

| Feel | Curve | Godot `Tween` |
|------|-------|---------------|
| UI or element popping in | overshoot | `TRANS_BACK`, `EASE_OUT` |
| Settling after motion | ease-out | `TRANS_CUBIC` or `TRANS_QUAD`, `EASE_OUT` |
| Wind-up before a strike | ease-in | `TRANS_CUBIC`, `EASE_IN` |
| Smooth both-ends travel | ease-in-out | `TRANS_SINE`, `EASE_IN_OUT` |
| Cartoonish landing | bounce or elastic | `TRANS_ELASTIC`, `TRANS_BOUNCE`, `EASE_OUT`; use sparingly |

## 3. The rest of the menu

- **Flash:** tint the sprite or material white for 1–3 frames on hit, then
  tween back. Cheap and hugely legible.
- **Knockback:** one clamped impulse away from the hit normal plus a brief
  control lockout, never a long one. Moving the body itself belongs to
  physics (`godot-physics`); the feel layer only triggers it.
- **Number pops:** spawn the damage number rising, fading, and easing out;
  fan out the horizontal drift so stacked hits separate.
- **Particles:** one short burst at the contact point. Pool the emitters;
  never instance and free per hit.
- **Freeze:** the hit-stop in the body. Scale duration with importance and
  optionally freeze only attacker plus target instead of the world.
- **Anticipation and follow-through:** a tiny wind-up before a big action and
  a settle after it. This is animation craft, not code (see `godot-animation`).
- **Post punch (vignette, zoom, chromatic aberration):** brief nudges reserved for big
  moments; they cheapen fast.

## 4. Accessibility toggles that ship

- **Shake strength** as a 0–100 % setting, default near three quarters.
- **Reduce flashing:** swap white flashes for a static tint. Even with flashing
  on, keep any large-area flash at or under three flashes in any one-second
  window (WCAG 2.3.1, the web accessibility flashing guideline).
- **Reduce camera motion:** cut shake roll and zoom punches alongside the
  shake slider.
