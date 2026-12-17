# Herman Heat-Set Inserts and Their Screws

The real dimensions behind the `long` and `short` shorthand in
[PRINTED_PARTS.md](PRINTED_PARTS.md): the hole each insert needs, and the
clearance hole and counterbore for the screw that goes into it.

Check this file before drawing a hole. A printed part can't be re-sized for a
different insert afterwards, so every hole of one kind gets exactly the same
size in every part.

Sizes marked \* were measured in the CAD but haven't been confirmed as the
standard yet.

## The inserts

All inserts are **Initeq** brass heat-set inserts.

| Insert | Thread | Length | Outer Ø | Hole Ø | Hole depth | Per planter |
|---|---|---|---|---|---|---|
| M3 long | M3 × 0.5 | TBD | TBD | 5.5 | 6.4 | 9 |
| M4 long | M4 × 0.7 | TBD | TBD | 6.1 | 8 | 31 |
| M5 short | M5 × 0.8 | TBD | TBD | 7.8 | 7 | 7 |

**Hole sizes and depths are final** (Nick, 2026-12-17): M3 Ø5.5, M4 Ø6.1, M5 Ø7.8, at the depths above. Every printed part uses them.

- **Length** and **outer Ø** are measured on the insert, at its widest point.
- **Hole Ø** is the diameter to model. Use Initeq's recommendation where they
  give one.
- **Hole depth** must be at least the insert length plus about 1 mm, so melted
  plastic has somewhere to go. It must also be deeper than the screw reaches
  past the part it clamps (see *Screw length* below).
- **The insert test block:** `insert test block.sc` now has three holes of the
  final size per insert (M3 5.5, M4 6.1, M5 7.8), each at the depth above. It
  ships as a practice print. Its parameters are `m3_test_d1`–`m5_test_d3` (d2
  and d3 follow d1), with the same `_depth` names as the parts. It was a test of
  M3 5.5 / 5.6 / 5.7 and M4 6.1 / 6.2 / 6.3 until the sizes were chosen.
- **Per planter** comes from the fastener totals in
  [PRINTED_PARTS.md](PRINTED_PARTS.md). Re-total it there, not here.

## The screws that go into them

Long and short inserts of one thread take the same screw holes.

| Thread | Screws used | Clearance Ø | Counterbore Ø | Counterbore depth | Seen in the CAD now |
|---|---|---|---|---|---|
| M3 | socket cap | TBD | TBD | TBD | Ø3.2 with Ø6 × 4 (motor), Ø3.3 with Ø6 × 3 (V-slot adapter) |
| M4 | socket cap, M4×12 (M4×8 in the electronics front) | TBD | TBD | TBD | Ø4.2 with Ø8 × 4 (Fusion gantry fronts), Ø4.5 with Ø9 × 4 (SolidCraft parts), Ø4.5 with Ø8 × 4 (SolidCraft rebuilds: left gantry front, electronics front) |
| M5 | socket cap, M5×16 | TBD | TBD | TBD | Ø5.2 with Ø9 × 5 (right gantry rear) |
| M5 | flat head, M5×10 | TBD | countersink, TBD | — | not checked yet |

A socket cap head is about 5.5 mm across for M3, 7 mm for M4 and 8.5 mm for
M5. Printed holes come out a little small, so leave about 0.5 mm around the
head in the counterbore.

Two sets of screws in the build don't go into inserts and aren't covered here: the
motor's four M3s go into the motor's own threads, and the gantry covers' M5s
go into M5 T-nuts in the V-slot rail through a 5.5 mm hole in the cover.
On the right side they also pass through the right gantry holder front's two
rail fins, which hold the end of the rail. Those fin holes are Ø5.2
(`fin_hole_d` in `gantry right.sc`).

## Screw length

A screw clamps two parts only if it runs out of thread before it hits the
bottom of the insert hole. Check every joint:

> screw length − plastic under the screw head < insert hole depth

The M4 joints are why the build uses **M4×12** rather than M4×16. The gantry
fronts and the sensor branch covers have 6 mm of plastic under the head, so
an M4×16 reaches 10 mm into an 8 mm-deep hole and bottoms out before the parts
are tight. An M4×12 reaches 6 mm and leaves room.

The electronics front is the exception. It is a 6 mm plate with a 4 mm-deep
counterbore, which leaves only 2 mm under the head. An M4×12 would reach 10 mm
and bottom out, so it takes **M4×8**, which reaches 6 mm.

## In the CAD

Each design in SolidCraft takes these sizes from named parameters rather than
typed numbers, so changing one value here and in the design updates every
hole:

| What | Parameters |
|---|---|
| M3 long insert | `m3_long_d`, `m3_long_depth` |
| M4 long insert | `m4_long_d`, `m4_long_depth` |
| M5 short insert | `m5_short_d`, `m5_short_depth` |
| M3 screw hole | `m3_clear_d`, `m3_cbore_d`, `m3_cbore_depth` |
| M4 screw hole | `m4_clear_d`, `m4_cbore_d`, `m4_cbore_depth` |
| M5 screw hole | `m5_clear_d`, `m5_cbore_d`, `m5_cbore_depth` |

Since 2026-12-17 every insert hole in every part follows these. The electronics
box's four M4 holes (typed as 6.2) and the sensor branch's four (typed as 5.8
and 5.2) were linked to `m4_long_d` / `m4_long_depth` then, and the left gantry
rear's five (typed as 5.8). Each part's STEP in `cad\prints\` was re-exported.
