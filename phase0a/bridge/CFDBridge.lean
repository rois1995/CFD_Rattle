import Mathlib.Algebra.Field.MinimalAxioms
import Mathlib.Algebra.Order.CompleteField
import Mathlib.Data.ZMod.Basic
import CFDLean.Schemes.Burgers.Rusanov
import CFDLean.Schemes.Burgers.RusanovStability

/-!
Reusable bare complete-ordered-field bridge connecting `CFD_Lean` exact-real theorems
(over Mathlib `ℝ`) to any bare complete ordered field `(R, 0, 1, +, *, neg, ≤)`
with no Mathlib types in the transported theorem statements.

The `IsIso` / `iso_of_bare` construction follows `rattle/antt/mathlib/grh/Bridge.lean`.
-/

namespace CFDBridge

universe u

/-- Inverse maps between a bare complete ordered field and Mathlib `ℝ`. -/
structure IsIso {R : Type u} (zero one : R) (add mul : R → R → R) (neg : R → R)
    (le : R → R → Prop) (φ : R → ℝ) (ψ : ℝ → R) : Prop where
  map_zero : φ zero = 0
  map_one : φ one = 1
  map_add : ∀ x y, φ (add x y) = φ x + φ y
  map_mul : ∀ x y, φ (mul x y) = φ x * φ y
  map_neg : ∀ x, φ (neg x) = -φ x
  map_le : ∀ x y, le x y ↔ φ x ≤ φ y
  right : ∀ y, φ (ψ y) = y
  left : ∀ x, ψ (φ x) = x

private theorem strict_of {K : Type u} [Field K] [LinearOrder K]
    (h1 : ∀ x y z : K, x ≤ y → x + z ≤ y + z)
    (h2 : ∀ x y : K, 0 ≤ x → 0 ≤ y → 0 ≤ x * y) :
    IsStrictOrderedRing K := by
  have : IsOrderedAddMonoid K := { add_le_add_left := fun a b h c => h1 a b c h }
  have : ZeroLEOneClass K := ⟨(le_total (0 : K) 1).elim id fun h => by
    have h3 := h2 (-1) (-1) (neg_nonneg.2 h) (neg_nonneg.2 h)
    rw [neg_mul_neg, mul_one] at h3
    exact h3⟩
  exact IsStrictOrderedRing.of_mul_pos fun a b ha hb =>
    lt_of_le_of_ne (h2 a b ha.le hb.le) (mul_ne_zero ha.ne' hb.ne').symm

private theorem arch_of {K : Type u} [Field K] [LinearOrder K] [IsStrictOrderedRing K]
    (lub : ∀ S : K → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → x ≤ c) →
      ∃ m, (∀ x, S x → x ≤ m) ∧ ∀ c, (∀ x, S x → x ≤ c) → m ≤ c) : Archimedean K := by
  refine archimedean_iff_nat_lt.2 (fun x => Classical.byContradiction fun h => ?_)
  obtain ⟨m, hm, hm'⟩ := lub (fun y => ∃ n : ℕ, (n : K) = y) ⟨_, 0, rfl⟩
    ⟨x, fun y hy => hy.elim fun n hn => not_lt.1 fun hlt => h ⟨n, lt_of_lt_of_eq hlt hn.symm⟩⟩
  have h1 : m ≤ m - 1 := hm' _ fun y hy => hy.elim fun n hn =>
    le_sub_iff_add_le.2 (hm _ ⟨n + 1, by rw [Nat.cast_succ, hn]⟩)
  exact not_lt.2 h1 (sub_one_lt m)

private theorem surj_of {K : Type u} [Field K] [LinearOrder K]
    (lub : ∀ S : K → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → x ≤ c) →
      ∃ m, (∀ x, S x → x ≤ m) ∧ ∀ c, (∀ x, S x → x ≤ c) → m ≤ c)
    (φ : K → ℝ) (hle : ∀ x y, x ≤ y ↔ φ x ≤ φ y) (hq : ∀ q : ℚ, φ (q : K) = (q : ℝ)) (y : ℝ) :
    ∃ x, φ x = y := by
  have low : ∀ q : ℚ, (q : ℝ) < y → φ (q : K) ≤ y := fun q h => (lt_of_eq_of_lt (hq q) h).le
  have up : ∀ q : ℚ, y < (q : ℝ) → ∀ x, φ x ≤ y → x ≤ (q : K) := fun q h x hx =>
    (hle _ _).2 (le_trans hx (lt_of_lt_of_eq h (hq q).symm).le)
  obtain ⟨m, hm, hm'⟩ := lub (fun x => φ x ≤ y)
    ((exists_rat_lt y).elim fun q h => ⟨_, low q h⟩)
    ((exists_rat_gt y).elim fun q h => ⟨_, up q h⟩)
  refine ⟨m, le_antisymm (not_lt.1 fun h => ?_) (not_lt.1 fun h => ?_)⟩
  · obtain ⟨q, h1, h2⟩ := exists_rat_btwn h
    exact not_lt.2 ((hle _ _).1 (hm' _ (up q h1))) (lt_of_eq_of_lt (hq q) h2)
  · obtain ⟨q, h1, h2⟩ := exists_rat_btwn h
    exact not_lt.2 ((hle _ _).1 (hm _ (low q h2))) (lt_of_lt_of_eq h1 (hq q).symm)

private theorem hom_of (K : Type u) [Field K] [LinearOrder K] [IsStrictOrderedRing K] [Archimedean K] :
    ∃ φ : K →+* ℝ, ∀ x y, x ≤ y ↔ φ x ≤ φ y :=
  ⟨(ConditionallyCompleteLinearOrderedField.inducedOrderRingHom K ℝ).toRingHom, fun _ _ =>
    (((ConditionallyCompleteLinearOrderedField.inducedOrderRingHom K ℝ).monotone'.strictMono_of_injective
      (RingHom.injective _)).le_iff_le).symm⟩

private theorem iso_of_field {K : Type u} [Field K] [LinearOrder K]
    (h1 : ∀ x y z : K, x ≤ y → x + z ≤ y + z)
    (h2 : ∀ x y : K, 0 ≤ x → 0 ≤ y → 0 ≤ x * y)
    (lub : ∀ S : K → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → x ≤ c) →
      ∃ m, (∀ x, S x → x ≤ m) ∧ ∀ c, (∀ x, S x → x ≤ c) → m ≤ c) :
    ∃ φ ψ, IsIso (0 : K) 1 (fun x y => x + y) (fun x y => x * y) (fun x => -x) (fun x y => x ≤ y) φ ψ := by
  have := strict_of h1 h2
  have := arch_of lub
  obtain ⟨φ, hle⟩ := hom_of K
  obtain ⟨ψ, hψ⟩ := Classical.axiomOfChoice (surj_of lub φ hle (map_ratCast φ))
  exact ⟨φ, ψ, φ.map_zero, φ.map_one, φ.map_add, φ.map_mul, φ.map_neg, hle, hψ,
    fun x => φ.injective (hψ (φ x))⟩

private theorem exists_inv {R : Type u} (zero one : R) (mul : R → R → R)
    (inv : ∀ x, ¬ x = zero → ∃ y, mul x y = one) :
    ∃ i : R → R, ∀ x, (¬ x = zero → mul x (i x) = one) ∧ (x = zero → i x = zero) :=
  Classical.axiomOfChoice (r := fun x y => (¬ x = zero → mul x y = one) ∧ (x = zero → y = zero)) fun x =>
    (Classical.em (x = zero)).elim (fun h => ⟨zero, fun h' => (h' h).elim, fun _ => rfl⟩)
      fun h => (inv x h).elim fun y hy => ⟨y, fun _ => hy, fun h' => (h h').elim⟩

@[reducible] private noncomputable def linOrd {R : Type u} (le : R → R → Prop)
    (le_refl : ∀ x, le x x) (le_trans : ∀ x y z, le x y → le y z → le x z)
    (le_antisymm : ∀ x y, le x y → le y x → x = y) (le_total : ∀ x y, le x y ∨ le y x) :
    LinearOrder R where
  le := le
  le_refl := le_refl
  le_trans := le_trans
  le_antisymm := le_antisymm
  le_total := le_total
  toDecidableLE := Classical.decRel _

/-- Any bare complete ordered field (17 elementary axioms) is order-ring isomorphic to Mathlib `ℝ`. -/
theorem iso_of_bare (R : Type u) (zero one : R) (add mul : R → R → R) (neg : R → R) (le : R → R → Prop)
    (add_assoc : ∀ x y z, add (add x y) z = add x (add y z)) (add_comm : ∀ x y, add x y = add y x)
    (add_zero : ∀ x, add x zero = x) (add_neg : ∀ x, add x (neg x) = zero)
    (mul_assoc : ∀ x y z, mul (mul x y) z = mul x (mul y z)) (mul_comm : ∀ x y, mul x y = mul y x)
    (mul_one : ∀ x, mul x one = x) (mul_add : ∀ x y z, mul x (add y z) = add (mul x y) (mul x z))
    (zero_ne_one : ¬ zero = one) (inv : ∀ x, ¬ x = zero → ∃ y, mul x y = one)
    (le_refl : ∀ x, le x x) (le_trans : ∀ x y z, le x y → le y z → le x z)
    (le_antisymm : ∀ x y, le x y → le y x → x = y) (le_total : ∀ x y, le x y ∨ le y x)
    (add_le_add : ∀ x y z, le x y → le (add x z) (add y z))
    (mul_nonneg : ∀ x y, le zero x → le zero y → le zero (mul x y))
    (lub : ∀ S : R → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → le x c) →
      ∃ m, (∀ x, S x → le x m) ∧ ∀ c, (∀ x, S x → le x c) → le m c) :
    ∃ φ ψ, IsIso zero one add mul neg le φ ψ :=
  (exists_inv zero one mul inv).elim fun i hi =>
    @iso_of_field R
      (@Field.ofMinimalAxioms R ⟨add⟩ ⟨mul⟩ ⟨neg⟩ ⟨i⟩ ⟨zero⟩ ⟨one⟩ add_assoc
        (fun x => (add_comm zero x).trans (add_zero x)) (fun x => (add_comm (neg x) x).trans (add_neg x))
        mul_assoc mul_comm (fun x => (mul_comm one x).trans (mul_one x)) (fun x => (hi x).1)
        ((hi zero).2 rfl) mul_add ⟨zero, one, zero_ne_one⟩)
      (linOrd le le_refl le_trans le_antisymm le_total) add_le_add mul_nonneg lub

section Preservation

variable {R : Type u} {zero one : R} {add mul : R → R → R} {neg : R → R} {le : R → R → Prop}
  {φ : R → ℝ} {ψ : ℝ → R}

theorem IsIso.inj (I : IsIso zero one add mul neg le φ ψ) {x y : R} (h : φ x = φ y) : x = y := by
  rw [← I.left x, h, I.left]

theorem IsIso.map_sub (I : IsIso zero one add mul neg le φ ψ)
    {sub : R → R → R} (hsub : ∀ x y, sub x y = add x (neg y)) (x y : R) :
    φ (sub x y) = φ x - φ y := by
  rw [hsub, I.map_add, I.map_neg, sub_eq_add_neg]

theorem IsIso.map_half (I : IsIso zero one add mul neg le φ ψ)
    {half : R} (hhalf : add half half = one) :
    φ half = (1 : ℝ) / 2 := by
  have h := congrArg φ hhalf
  rw [I.map_add, I.map_one] at h
  linarith

theorem IsIso.map_abs (I : IsIso zero one add mul neg le φ ψ)
    {abs : R → R} (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x)) (x : R) :
    φ (abs x) = |φ x| := by
  obtain ⟨hnn, hcase⟩ := habs x
  have hnn' : 0 ≤ φ (abs x) := by
    have := (I.map_le zero (abs x)).1 hnn
    rwa [I.map_zero] at this
  rcases hcase with h | h
  · have hx : φ (abs x) = φ x := congrArg φ h
    rw [hx] at hnn' ⊢
    exact (abs_of_nonneg hnn').symm
  · have hx : φ (abs x) = -φ x := (congrArg φ h).trans (I.map_neg x)
    rw [hx] at hnn' ⊢
    have hle : φ x ≤ 0 := by linarith
    exact (abs_of_nonpos hle).symm

theorem IsIso.map_max (I : IsIso zero one add mul neg le φ ψ)
    {rmax : R → R → R}
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (x y : R) :
    φ (rmax x y) = max (φ x) (φ y) := by
  obtain ⟨hx, hy, hcase⟩ := hmax x y
  have hx' : φ x ≤ φ (rmax x y) := (I.map_le x (rmax x y)).1 hx
  have hy' : φ y ≤ φ (rmax x y) := (I.map_le y (rmax x y)).1 hy
  rcases hcase with h | h
  · have heq : φ (rmax x y) = φ x := congrArg φ h
    rw [heq] at hy' ⊢
    exact (max_eq_left hy').symm
  · have heq : φ (rmax x y) = φ y := congrArg φ h
    rw [heq] at hx' ⊢
    exact (max_eq_right hx').symm

end Preservation

section BurgersBare

variable {R : Type u}

/-- Bare-field Burgers physical flux `u * u * (1/2)`. -/
def pfluxR (half : R) (mul : R → R → R) (u : R) : R :=
  mul (mul u u) half

/-- Bare-field Burgers Rusanov wave speed `max(|uL|, |uR|)`. -/
def wspeedR (abs : R → R) (rmax : R → R → R) (uL uR : R) : R :=
  rmax (abs uL) (abs uR)

/-- Bare-field Burgers Rusanov numerical flux matching `burgers1d/specs/Lib.antt:28-31`. -/
def rfluxR (half : R) (add sub mul : R → R → R) (abs : R → R) (rmax : R → R → R) (uL uR : R) : R :=
  sub
    (mul (add (pfluxR half mul uL) (pfluxR half mul uR)) half)
    (mul (mul (wspeedR abs rmax uL uR) half) (sub uR uL))

/-- Bare-field 8-cell periodic Forward-Euler Burgers step matching `burgers1d/specs/Lib.antt:80-86`. -/
def stepCellR (half : R) (add sub mul : R → R → R) (abs : R → R) (rmax : R → R → R)
    (next8 prev8 : ℕ → ℕ) (lam : R) (u : ℕ → R) (i : ℕ) : R :=
  sub (u i)
    (mul lam
      (sub
        (rfluxR half add sub mul abs rmax (u i) (u (next8 i)))
        (rfluxR half add sub mul abs rmax (u (prev8 i)) (u i))))

private theorem map_pfluxR {zero one half : R} {add mul : R → R → R} {neg : R → R}
    {le : R → R → Prop} {φ : R → ℝ} {ψ : ℝ → R}
    (I : IsIso zero one add mul neg le φ ψ) (hhalf : add half half = one) (u : R) :
    φ (pfluxR half mul u) = CFDLean.Burgers.physicalFlux (φ u) := by
  simp only [pfluxR, CFDLean.Burgers.physicalFlux]
  rw [I.map_mul, I.map_mul, I.map_half hhalf]
  ring

private theorem map_wspeedR {zero one : R} {add mul : R → R → R} {neg : R → R}
    {le : R → R → Prop} {φ : R → ℝ} {ψ : ℝ → R}
    (I : IsIso zero one add mul neg le φ ψ)
    {abs : R → R} (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    {rmax : R → R → R}
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (uL uR : R) :
    φ (wspeedR abs rmax uL uR) = CFDLean.Burgers.Rusanov.waveSpeed (φ uL) (φ uR) := by
  simp only [wspeedR, CFDLean.Burgers.Rusanov.waveSpeed]
  rw [I.map_max hmax, I.map_abs habs, I.map_abs habs]

private theorem map_rfluxR {zero one half : R} {add sub mul : R → R → R} {neg : R → R}
    {le : R → R → Prop} {φ : R → ℝ} {ψ : ℝ → R}
    (I : IsIso zero one add mul neg le φ ψ)
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one)
    {abs : R → R} (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    {rmax : R → R → R}
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (uL uR : R) :
    φ (rfluxR half add sub mul abs rmax uL uR) =
      CFDLean.Burgers.Rusanov.eval (φ uL) (φ uR) := by
  simp only [rfluxR, CFDLean.Burgers.Rusanov.eval]
  rw [I.map_sub hsub, I.map_mul, I.map_add, map_pfluxR I hhalf uL, map_pfluxR I hhalf uR,
    I.map_half hhalf, I.map_mul, I.map_mul, map_wspeedR I habs hmax uL uR,
    I.map_half hhalf, I.map_sub hsub]
  ring

/-- Transported `CFDLean.Burgers.Rusanov.consistent` over any bare complete ordered field. -/
theorem burgers_rusanov_consistent
    (R : Type u) (zero one half : R) (add sub mul : R → R → R) (neg : R → R)
    (le : R → R → Prop) (abs : R → R) (rmax : R → R → R)
    (add_assoc : ∀ x y z, add (add x y) z = add x (add y z)) (add_comm : ∀ x y, add x y = add y x)
    (add_zero : ∀ x, add x zero = x) (add_neg : ∀ x, add x (neg x) = zero)
    (mul_assoc : ∀ x y z, mul (mul x y) z = mul x (mul y z)) (mul_comm : ∀ x y, mul x y = mul y x)
    (mul_one : ∀ x, mul x one = x) (mul_add : ∀ x y z, mul x (add y z) = add (mul x y) (mul x z))
    (zero_ne_one : ¬ zero = one) (inv : ∀ x, ¬ x = zero → ∃ y, mul x y = one)
    (le_refl : ∀ x, le x x) (le_trans : ∀ x y z, le x y → le y z → le x z)
    (le_antisymm : ∀ x y, le x y → le y x → x = y) (le_total : ∀ x y, le x y ∨ le y x)
    (add_le_add : ∀ x y z, le x y → le (add x z) (add y z))
    (mul_nonneg : ∀ x y, le zero x → le zero y → le zero (mul x y))
    (lub : ∀ S : R → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → le x c) →
      ∃ m, (∀ x, S x → le x m) ∧ ∀ c, (∀ x, S x → le x c) → le m c)
    (hsub : ∀ x y, sub x y = add x (neg y))
    (hhalf : add half half = one)
    (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (u : R) :
    rfluxR half add sub mul abs rmax u u = pfluxR half mul u := by
  obtain ⟨φ, ψ, I⟩ := iso_of_bare R zero one add mul neg le add_assoc add_comm add_zero add_neg
    mul_assoc mul_comm mul_one mul_add zero_ne_one inv le_refl le_trans le_antisymm le_total
    add_le_add mul_nonneg lub
  apply I.inj
  rw [map_rfluxR I hsub hhalf habs hmax u u, map_pfluxR I hhalf u]
  exact CFDLean.Burgers.Rusanov.consistent (φ u)

private theorem zmod8_next_val (j : ZMod 8) :
    ((CFDLean.Periodic.zmodGrid 8).next j).val = (j.val + 1) % 8 := by
  fin_cases j <;> rfl

private theorem zmod8_prev_val (j : ZMod 8) :
    ((CFDLean.Periodic.zmodGrid 8).prev j).val = (j.val + 7) % 8 := by
  fin_cases j <;> rfl

/-- Membership in `{0, 1, 2, 3, 4, 5, 6, 7}` using only `Nat` equality and disjunction. -/
abbrev in8 (i : ℕ) : Prop :=
  i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7

private theorem in8_of_lt {i : ℕ} (hi : i < 8) : in8 i := by
  unfold in8; omega

private theorem lt_of_in8 {i : ℕ} (hi : in8 i) : i < 8 := by
  rcases hi with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> omega

/-- Transported `CFDLean.Burgers.Rusanov.step_bounds` (8-cell periodic) over any bare complete ordered field. -/
theorem burgers_rusanov_step_bounds
    (R : Type u) (zero one half : R) (add sub mul : R → R → R) (neg : R → R)
    (le : R → R → Prop) (abs : R → R) (rmax : R → R → R)
    (add_assoc : ∀ x y z, add (add x y) z = add x (add y z)) (add_comm : ∀ x y, add x y = add y x)
    (add_zero : ∀ x, add x zero = x) (add_neg : ∀ x, add x (neg x) = zero)
    (mul_assoc : ∀ x y z, mul (mul x y) z = mul x (mul y z)) (mul_comm : ∀ x y, mul x y = mul y x)
    (mul_one : ∀ x, mul x one = x) (mul_add : ∀ x y z, mul x (add y z) = add (mul x y) (mul x z))
    (zero_ne_one : ¬ zero = one) (inv : ∀ x, ¬ x = zero → ∃ y, mul x y = one)
    (le_refl : ∀ x, le x x) (le_trans : ∀ x y z, le x y → le y z → le x z)
    (le_antisymm : ∀ x y, le x y → le y x → x = y) (le_total : ∀ x y, le x y ∨ le y x)
    (add_le_add : ∀ x y z, le x y → le (add x z) (add y z))
    (mul_nonneg : ∀ x y, le zero x → le zero y → le zero (mul x y))
    (lub : ∀ S : R → Prop, (∃ x, S x) → (∃ c, ∀ x, S x → le x c) →
      ∃ m, (∀ x, S x → le x m) ∧ ∀ c, (∀ x, S x → le x c) → le m c)
    (hsub : ∀ x y, sub x y = add x (neg y))
    (hhalf : add half half = one)
    (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (next8 prev8 : ℕ → ℕ)
    (hnext : next8 0 = 1 ∧ next8 1 = 2 ∧ next8 2 = 3 ∧ next8 3 = 4 ∧
             next8 4 = 5 ∧ next8 5 = 6 ∧ next8 6 = 7 ∧ next8 7 = 0)
    (hprev : prev8 0 = 7 ∧ prev8 1 = 0 ∧ prev8 2 = 1 ∧ prev8 3 = 2 ∧
             prev8 4 = 3 ∧ prev8 5 = 4 ∧ prev8 6 = 5 ∧ prev8 7 = 6)
    (lam : R) (u : ℕ → R) (m M : R) (i : ℕ)
    (hi : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7)
    (hlam : le zero lam)
    (hcfl : ∀ j, (j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 5 ∨ j = 6 ∨ j = 7) →
      le (mul lam (wspeedR abs rmax (u j) (u (next8 j)))) half)
    (hbounds : ∀ j, (j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 5 ∨ j = 6 ∨ j = 7) →
      le m (u j) ∧ le (u j) M) :
    le m (stepCellR half add sub mul abs rmax next8 prev8 lam u i) ∧
      le (stepCellR half add sub mul abs rmax next8 prev8 lam u i) M := by
  obtain ⟨φ, ψ, I⟩ := iso_of_bare R zero one add mul neg le add_assoc add_comm add_zero add_neg
    mul_assoc mul_comm mul_one mul_add zero_ne_one inv le_refl le_trans le_antisymm le_total
    add_le_add mul_nonneg lub
  have hnext_eq : ∀ k, k < 8 → next8 k = (k + 1) % 8 := by
    intro k hk
    rcases in8_of_lt hk with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · exact hnext.1
    · exact hnext.2.1
    · exact hnext.2.2.1
    · exact hnext.2.2.2.1
    · exact hnext.2.2.2.2.1
    · exact hnext.2.2.2.2.2.1
    · exact hnext.2.2.2.2.2.2.1
    · exact hnext.2.2.2.2.2.2.2
  have hprev_eq : ∀ k, k < 8 → prev8 k = (k + 7) % 8 := by
    intro k hk
    rcases in8_of_lt hk with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
    · exact hprev.1
    · exact hprev.2.1
    · exact hprev.2.2.1
    · exact hprev.2.2.2.1
    · exact hprev.2.2.2.2.1
    · exact hprev.2.2.2.2.2.1
    · exact hprev.2.2.2.2.2.2.1
    · exact hprev.2.2.2.2.2.2.2
  let g := CFDLean.Periodic.zmodGrid 8
  let uR : ZMod 8 → ℝ := fun j => φ (u j.val)
  have hdx : (0 : ℝ) < 1 := zero_lt_one
  have hdt : (0 : ℝ) ≤ φ lam := by
    have h := (I.map_le zero lam).1 hlam
    rwa [I.map_zero] at h
  have hcflR : ∀ j : ZMod 8,
      2 * (φ lam * CFDLean.Burgers.Rusanov.waveSpeed (uR j) (uR (g.next j))) ≤ 1 := by
    intro j
    have hj : j.val < 8 := j.val_lt
    have h := (I.map_le _ _).1 (hcfl j.val (in8_of_lt hj))
    rw [I.map_mul, map_wspeedR I habs hmax, I.map_half hhalf, hnext_eq j.val hj,
      ← zmod8_next_val j] at h
    linarith
  have hmR : ∀ j : ZMod 8, φ m ≤ uR j := fun j => (I.map_le _ _).1 (hbounds j.val (in8_of_lt j.val_lt)).1
  have hMR : ∀ j : ZMod 8, uR j ≤ φ M := fun j => (I.map_le _ _).1 (hbounds j.val (in8_of_lt j.val_lt)).2
  let iZ : ZMod 8 := (i : ZMod 8)
  have hi_lt : i < 8 := lt_of_in8 hi
  have hiZ : iZ.val = i := ZMod.val_natCast_of_lt hi_lt
  have hstep := CFDLean.Burgers.Rusanov.step_bounds g 1 (φ lam) hdx hdt uR (φ m) (φ M) hcflR hmR hMR iZ
  have hstep_eq :
      φ (stepCellR half add sub mul abs rmax next8 prev8 lam u i) =
        CFDLean.Time.ForwardEuler.step (φ lam)
          (CFDLean.Scalar.FiniteVolume.rhs g 1 CFDLean.Burgers.Rusanov.numericalFlux) uR iZ := by
    simp only [stepCellR, CFDLean.Time.ForwardEuler.step, CFDLean.Scalar.FiniteVolume.rhs,
      CFDLean.Scalar.FiniteVolume.interfaceFlux, CFDLean.Burgers.Rusanov.numericalFlux,
      CFDLean.Periodic.Grid.next_prev, uR, g]
    rw [I.map_sub hsub, I.map_mul, I.map_sub hsub,
      map_rfluxR I hsub hhalf habs hmax, map_rfluxR I hsub hhalf habs hmax,
      hnext_eq i hi_lt, hprev_eq i hi_lt, ← hiZ, ← zmod8_next_val iZ, ← zmod8_prev_val iZ]
    ring
  rw [I.map_le, I.map_le, hstep_eq]
  exact hstep

end BurgersBare

end CFDBridge
