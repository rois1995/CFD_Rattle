# Design of Phase 2B: Triangles on the Solver of Phase 1R

The rule of this phase: a mesh of triangles is a new mesh, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out.

## 1. What `B2-1` Adds: the Mesh and its Validator

**The lists.** A mesh of triangles has points, sides and faces. Side `s = 3 c + j` is side `j` of cell `c`. It goes from the point `corner[s]` to the next corner of the cell, against the clock. `face[s]` is the face of this side. `owner[f]` is the side of the owner of face `f`. `other[f]` is the side of the neighbour, or a number that is not a side: then the face is on the boundary.

**Why whole numbers.** The law `MeshContract` asks for areas that add to zero exactly, and for the exact opposite area on the two sides of a face. With any `f64` corners this is false: `x1 - x0` is rounded. So a corner is a pair of whole numbers, and one unit is `2^-20`. The differences, the products and the scale then have no rounding error. This is proved, not assumed (`width` and `area_exact`; the lemmas for one operation are in `specs/Whole.antt`). The mesh does not store areas or volumes. They come from the corners, so they cannot disagree with them.

**The validator** `check` is a loop over the sides, one over the faces and one over the cells. If it returns `true`, `MeshOk` holds, and all laws of `Mesh<2>` and `NearMesh<2>` follow. If it returns `false`, nothing is said: the validator can refuse a mesh that has the laws, for example one with a very small cell.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/FixedMesh.lean`, `decode?`: each index is in range, owner and neighbour are different cells, each volume passes a test | `sizes`, `side_drawn`, `side_known`, `face_joined`, `all_wide` | changed: it tests more. It also ties sides to faces, and the direction of the neighbour |
| `CaseFile/Indexed.lean`: the volumes and the areas are data. The guide says: closure, and agreement of polygon, volume and area, are the case author's responsibility | volumes and areas are computed from the corners; closure is a theorem | changed: here the validator is responsible |
| owner and neighbour are different cells | the two sides of a face are different sides | changed: the laws need only different sides. Two sides of one cell cannot pass, because the neighbour side must go the other way round and the cell must have a positive area; this remark is not a theorem here |
| cells with three or more vertices | three | left out: other polygons |
| any finite coordinate and area | corners on multiples of `2^-20`, from `0` to `2^20`; each side at most `1` in `x` and in `y`; cell area from `1/1024` to `1024` | changed: the limits of the interface (`AreaOk`, `WidthOk`) and of the exact numbers. Some other meshes fit after a move and a scale by a power of two: then every side must be at most `1`, every cell area at least `1/1024`, and every corner on a multiple of `2^-20`. The largest cell area with such sides is `1/2`, so the areas of the cells may differ by a factor of at most `512` |
| faces first, then boundary faces | one list of faces | changed: the caller chooses the order. The sum of a cell goes over its three sides in the order `j = 0, 1, 2` |
| `Contracts/IndexedBalance.lean`: the balance of a step on indexed records | `SidesCount` for `triangles`; the balance is the theorem of `R1-3` for every mesh | followed |
| `benchmarks/ReviewCases/OrientedTriangles.lean`, `triangle_closes`: the area vectors of a triangle add to zero, in rational numbers | `closed`, for the `f64` areas that the code uses | followed, and tied to the code |

**What the validator does not say.** It does not test that two cells do not overlap. It does not test that a boundary face has no other boundary face on the same place, so a crack in the mesh passes as two boundaries. The conservation laws hold also for such meshes; the picture is wrong.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 2. What `B2-2` Adds: the Gas on Triangles

Only a program and its tables. The gas, the flux, the boundary, the time method and the solver are those of Phases 1R and 2A.

**The scale.** The case `fixed-euler-triangles` has areas with a component `2`, and the interface allows at most `1` (`AreaOk`). The limit is a law of every mesh, so it also holds when a run only compares numbers. The way out changes no interface: all lengths and the time step are times `1/2`. Then the areas are times `1/2` and the measures times `1/4`. The new cell is `u - (dt / V) R`. `dt / V` is times `2`, and `R` is times `1/2`. All factors are powers of two, so no digit changes, if no number is too small or too large for `f64`.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `cases/fixed-euler-triangles.json` | `pair` in `triangles_gas`, with lengths and time step times `1/2` | followed, bit by bit |
| `boundary_condition`: `copy-owner` | `Constant { edge: Outflow {} }`: outside is the state of the owner | followed |
| `Exec/FixedMesh.lean`, `advance`: `u - (dt / V) R` | `quotient_ieee` (`R1-2`) | followed, bit by bit |
| `scatter`: a loop over the faces adds to the owner and subtracts from the neighbour | a loop over the three sides of a cell | changed: the same terms; the last one is the same, so the bits are too |
| the volumes and areas of the file | computed from the corners | changed: the same numbers in these cases |
| `"policy": "fixed"` | `Fixed` | followed |
| `"policy": "adaptive"` | not here | left out: the other cases with triangles do not need it |
| `cases/fixed-scalar-triangles.json` (advection), `cases/hll-burgers-indexed-triangles.json` | not here | left out: both have a `prescribed` boundary, with one number for each face. There is no such boundary block here |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**
