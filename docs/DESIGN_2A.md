# Design of Phase 2A: 2D on the Solver of Phase 1R

The rule of this phase: 2D is a new mesh and a new model, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out.

## 1. What `A2-1` Adds: the Grid, the Rates of the Cells, Burgers

**The grid** (`blocks/meshes/grid`) is made of two directions. A direction (`Way`) says for each cell which cell is the next one and which face is behind it. A ring has no end faces. An open direction has one end face for each row or column. One theorem (`crossed_mesh`) takes the laws of two directions and gives the laws of the mesh. So the proof of a row and the proof of a column are the same proof, and an open side needs no new proof.

**The step rate** (`blocks/rates`) is a new `Pace`: the largest rate of the cells. The rate of a cell is the sum of the speeds of its sides over two times its measure. The code asks only for a `NearMesh`; it does not know that the mesh is a grid.

**Burgers in 2D** (`blocks/models/burgers2`): the flux through an area `(a1, a2)` is that of Burgers on a line with the area `a1 + a2`. The laws are those of the line at this area.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/PeriodicMesh2D.lean`: `N x N` cells of width `1/N` | `Grid`: `nx` columns, `ny` rows, widths `hx`, `hy` at run time | changed: more general. With `nx = ny = 16` and `hx = hy = 1/16` the measures and the areas are the same numbers |
| `interior`: first the faces across the rows, then those across the columns, each with its owner, its neighbour and its area | the same numbers and the same direction; the area `(q, -(s q))` is `(hy, -0)` | followed |
| `boundary`: empty | end faces of the open rows and columns | changed: an open side is possible; `A2-3` needs it |
| the shear `s` | not here | left out: the cells are rectangles. The solver and the laws of a mesh do not need rectangles; a sheared grid would be another `impl` of `Mesh<2>` |
| `2 <= N` | `1 <= nx`, `1 <= ny` | changed: a ring of one cell is allowed, as on the line (`R1-2`) |
| `centers`, `midpoints`, `scaleSquared` | not here | left out: first order does not need them; `A2-5` says what second order needs |
| `Exec/FV/Contracts/Periodic2DBalance.lean`: measures are positive, the areas of a cell add to zero, what one cell loses another one gets | `MeshContract`, `SidesCount` for `Grid`; the balance of the step is the theorem of `R1-3` for every mesh | followed |
| `Exec/FV/CellRates.lean`: rate of a cell, step = CFL number / largest rate | `CellRates` in `Cfl` with length `1` | followed, bit by bit in the reference case. `CFD_Lean` rejects a bad rate at each face and each cell; here `Cfl` rejects a largest rate below `0` or above `2^42` |
| sum over all faces, in the order of their numbers | sum over the four sides of a cell, in the order of `ByFace` | changed: for each cell the same numbers are added. Only the first two (the faces of the row) can be in another order, and this does not change the bits; `SidesCount` is the theorem that the exact sums are equal |
| Burgers in 2D: flux `(u^2/2, u^2/2)` | `Burgers2` | followed, bit by bit |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**
