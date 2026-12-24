import CFDBridge
import CFDLean.Schemes.Euler.FV1DPositivity

/-!
Transport of three `CFD_Lean` 1D Euler theorems to any bare complete ordered field, reusing
`CFDBridge.iso_of_bare`. The transported statements hold no Mathlib type and no division or
square root: velocity, pressure and sound speed are fixed by the relations in `primR`.
-/

namespace CFDEulerBridge

open CFDBridge

universe u

variable {R : Type u}

/-- `r * u = m`, `p = (g - 1) * (E - m * u / 2)`, `0 ≤ c`, `r * c² = g * p`.
The theorems below write it out, so that no `Prop`-valued definition is in their statements. -/
private abbrev primR (zero one half : R) (sub mul : R → R → R) (le : R → R → Prop) (g r m e u p c : R) : Prop :=
  mul r u = m ∧ p = mul (sub g one) (sub e (mul (mul m u) half)) ∧
    le zero c ∧ mul r (mul c c) = mul g p

/-- Characteristic speed `|u| + c`. -/
def endR (add : R → R → R) (abs : R → R) (u c : R) : R := add (abs u) c

/-- Rusanov flux of one component. -/
def faceR (half : R) (add sub mul : R → R → R) (a fl fr ul ur : R) : R :=
  sub (mul (add fl fr) half) (mul (mul a half) (sub ur ul))

/-- Forward-Euler update of one component, `lam = dt / dx`. -/
def updR (half : R) (add sub mul : R → R → R) (lam al ar fl fc fr ul uc ur : R) : R :=
  sub uc (mul lam (sub (faceR half add sub mul ar fc fr uc ur) (faceR half add sub mul al fl fc ul uc)))

private def cons (r m e : ℝ) : CFDLean.Conservative 1 := ⟨r, fun _ => m, e⟩

private theorem pressure_real {g r m e u p : ℝ} (_hr : r ≠ 0) (hu : r * u = m)
    (hp : p = (g - 1) * (e - m * u * (1 / 2))) : (cons r m e).pressure g = p := by
  subst hu
  rw [hp]
  simp only [cons, CFDLean.Conservative.pressure, CFDLean.squareSum, Finset.univ_unique,
    Finset.sum_singleton]
  field_simp

private theorem speed_real {g r m e u p c : ℝ} (hr : 0 < r) (hu : r * u = m)
    (hp : p = (g - 1) * (e - m * u * (1 / 2))) (hc : 0 ≤ c) (hs : r * (c * c) = g * p) :
    CFDLean.Euler1D.endpointSpeed g (CFDLean.Euler1D.encode (cons r m e)) = |u| + c := by
  have hP := pressure_real hr.ne' hu hp
  have h1 : m / r = u := by rw [← hu]; field_simp
  have h2 : g * p / r = c ^ 2 := by rw [← hs]; field_simp
  simp only [CFDLean.Euler1D.endpointSpeed, CFDLean.Euler1D.decode_encode, hP]
  change |m / r| + Real.sqrt (g * p / r) = _
  rw [h1, h2, Real.sqrt_sq hc]

private theorem flux_real {g r m e u p : ℝ} (hr : r ≠ 0) (hu : r * u = m)
    (hp : p = (g - 1) * (e - m * u * (1 / 2))) :
    CFDLean.Euler1D.flux g (CFDLean.Euler1D.encode (cons r m e)) = ![m, m * u + p, (e + p) * u] := by
  have hP := pressure_real hr hu hp
  have h1 : m / r = u := by rw [← hu]; field_simp
  rw [CFDLean.Euler1D.flux, CFDLean.Euler1D.decode_encode, CFDLean.physicalFlux, hP]
  simp only [CFDLean.Euler1D.encode, CFDLean.dot, cons, Finset.univ_unique, Finset.sum_singleton,
    mul_one, h1]

section Maps

variable {zero one half : R} {add sub mul : R → R → R} {neg : R → R}
  {le : R → R → Prop} {φ : R → ℝ} {ψ : ℝ → R}

private theorem pos_of (I : IsIso zero one add mul neg le φ ψ) {x : R} (h : ¬ le x zero) : 0 < φ x := by
  rw [I.map_le, I.map_zero] at h
  exact not_le.1 h

private theorem of_pos (I : IsIso zero one add mul neg le φ ψ) {x : R} (h : 0 < φ x) : ¬ le x zero := by
  rw [I.map_le, I.map_zero]
  exact not_le.2 h

private theorem prim_real (I : IsIso zero one add mul neg le φ ψ)
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one) {g r m e u p c : R}
    (h : primR zero one half sub mul le g r m e u p c) :
    φ r * φ u = φ m ∧ φ p = (φ g - 1) * (φ e - φ m * φ u * (1 / 2)) ∧
      0 ≤ φ c ∧ φ r * (φ c * φ c) = φ g * φ p := by
  obtain ⟨h1, h2, h3, h4⟩ := h
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [← I.map_mul, h1]
  · rw [h2, I.map_mul, I.map_sub hsub, I.map_sub hsub, I.map_mul, I.map_mul, I.map_half hhalf, I.map_one]
  · have := (I.map_le _ _).1 h3
    rwa [I.map_zero] at this
  · rw [← I.map_mul, ← I.map_mul, h4, I.map_mul]

private theorem map_faceR (I : IsIso zero one add mul neg le φ ψ)
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one) (a fl fr ul ur : R) :
    φ (faceR half add sub mul a fl fr ul ur) =
      1 / 2 * (φ fl + φ fr) - φ a / 2 * (φ ur - φ ul) := by
  simp only [faceR, I.map_sub hsub, I.map_mul, I.map_add, I.map_half hhalf]
  ring

end Maps

private theorem val_next (n : ℕ) (j : ZMod (n + 1)) :
    ((CFDLean.Periodic.zmodGrid (n + 1)).next j).val = (j.val + 1) % (n + 1) := by
  change (j + 1).val = _
  rw [ZMod.val_add, ZMod.val_one_eq_one_mod, Nat.add_mod_mod]

/-- The Rusanov face of two equal admissible states is the flux (from `CFDLean.Euler1D.face_consistent`).
This holds for any flux function, so it does not test the flux formulas. -/
theorem euler_face_consistent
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
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one)
    (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (g r m e v p c : R) (hg : ¬ le g one) (hr : ¬ le r zero) (hp : ¬ le p zero)
    (hprim : mul r v = m ∧ p = mul (sub g one) (sub e (mul (mul m v) half)) ∧
      le zero c ∧ mul r (mul c c) = mul g p) :
    faceR half add sub mul (rmax (endR add abs v c) (endR add abs v c)) m m r r = m ∧
    faceR half add sub mul (rmax (endR add abs v c) (endR add abs v c))
      (add (mul m v) p) (add (mul m v) p) m m = add (mul m v) p ∧
    faceR half add sub mul (rmax (endR add abs v c) (endR add abs v c))
      (mul (add e p) v) (mul (add e p) v) e e = mul (add e p) v := by
  obtain ⟨φ, ψ, I⟩ := iso_of_bare R zero one add mul neg le add_assoc add_comm add_zero add_neg
    mul_assoc mul_comm mul_one mul_add zero_ne_one inv le_refl le_trans le_antisymm le_total
    add_le_add mul_nonneg lub
  have hr' := pos_of I hr
  have hg' : 1 < φ g := by
    rw [I.map_le, I.map_one] at hg
    exact not_le.1 hg
  obtain ⟨h1, h2, h3, h4⟩ := prim_real I hsub hhalf hprim
  have hP := pressure_real hr'.ne' h1 h2
  have hadm : (cons (φ r) (φ m) (φ e)).Admissible (φ g) := ⟨hr', by rw [hP]; exact pos_of I hp⟩
  have key := congrArg CFDLean.Euler1D.encode (CFDLean.Euler1D.face_consistent (φ g) hg' _ hadm)
  have hF := flux_real hr'.ne' h1 h2
  have hrhs : CFDLean.Euler1D.encode
      (CFDLean.physicalFlux (φ g) (cons (φ r) (φ m) (φ e)) (fun _ => 1)) =
      ![φ m, φ m * φ v + φ p, (φ e + φ p) * φ v] := by
    rw [← hF, CFDLean.Euler1D.flux, CFDLean.Euler1D.decode_encode]
  rw [hrhs, CFDLean.Euler1D.face, CFDLean.Euler1D.encode_decode] at key
  have hS : CFDLean.Euler1D.speed (φ g) (CFDLean.Euler1D.encode (cons (φ r) (φ m) (φ e)))
      (CFDLean.Euler1D.encode (cons (φ r) (φ m) (φ e))) = φ (rmax (endR add abs v c) (endR add abs v c)) := by
    rw [CFDLean.Euler1D.speed, speed_real hr' h1 h2 h3 h4, I.map_max hmax, endR, I.map_add, I.map_abs habs]
  simp only [CFDLean.FV1D.face, hF, hS] at key
  have k0 := congrFun key 0
  have k1 := congrFun key 1
  have k2 := congrFun key 2
  simp only [CFDLean.Euler1D.encode, cons, Pi.sub_apply, Pi.add_apply, Pi.smul_apply, smul_eq_mul,
    Matrix.cons_val_zero, Matrix.cons_val_one, Matrix.cons_val_two, Matrix.head_cons, Matrix.tail_cons] at k0 k1 k2
  refine ⟨I.inj ?_, I.inj ?_, I.inj ?_⟩
  · rw [map_faceR I hsub hhalf]; exact k0
  · rw [map_faceR I hsub hhalf, I.map_add, I.map_mul]; exact k1
  · rw [map_faceR I hsub hhalf, I.map_mul, I.map_add]; exact k2

/-- Transported `CFDLean.pressure_toConservative` in one dimension: with `m = r v` and
`E = p / (g - 1) + r v² / 2`, the pressure of the conservative state is `p`.
`k` stands for `1 / (g - 1)`. -/
theorem euler_pressure_of_primitive
    (R : Type u) (zero one half : R) (add sub mul : R → R → R) (neg : R → R)
    (le : R → R → Prop)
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
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one)
    (g k r v p : R) (hr : ¬ r = zero) (hk : mul k (sub g one) = one) :
    mul (sub g one)
      (sub (add (mul p k) (mul (mul (mul r v) v) half)) (mul (mul (mul r v) v) half)) = p := by
  obtain ⟨φ, ψ, I⟩ := iso_of_bare R zero one add mul neg le add_assoc add_comm add_zero add_neg
    mul_assoc mul_comm mul_one mul_add zero_ne_one inv le_refl le_trans le_antisymm le_total
    add_le_add mul_nonneg lub
  have hr' : φ r ≠ 0 := fun h => hr (I.inj (h.trans I.map_zero.symm))
  have hk' : φ k * (φ g - 1) = 1 := by
    have h := congrArg φ hk
    rwa [I.map_mul, I.map_sub hsub, I.map_one] at h
  have hg1 : φ g - 1 ≠ 0 := right_ne_zero_of_mul_eq_one hk'
  have hkv : φ k = 1 / (φ g - 1) := by field_simp; exact hk'
  have key := CFDLean.pressure_toConservative (φ g)
    (⟨φ r, fun _ => φ v, φ p⟩ : CFDLean.Primitive 1) (sub_ne_zero.1 hg1) hr'
  simp only [CFDLean.Conservative.pressure, CFDLean.Primitive.toConservative, CFDLean.squareSum,
    Finset.univ_unique, Finset.sum_singleton] at key
  apply I.inj
  rw [I.map_mul, I.map_sub hsub, I.map_sub hsub, I.map_add]
  simp only [I.map_mul, I.map_half hhalf, I.map_one]
  refine Eq.trans ?_ key
  rw [hkv]
  field_simp

/-- Transported `CFDLean.Euler1D.step_admissible` on `n + 1` periodic cells `0 .. n`.
Cell membership `k ≤ n` is written `∃ q, k + q = n`; `lam` is `dt / dx`. The conclusion is
`0 < ρ'` and `0 < p'` for the updated conservative state. -/
theorem euler_step_admissible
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
    (hsub : ∀ x y, sub x y = add x (neg y)) (hhalf : add half half = one)
    (habs : ∀ x, le zero (abs x) ∧ (abs x = x ∨ abs x = neg x))
    (hmax : ∀ x y, le x (rmax x y) ∧ le y (rmax x y) ∧ (rmax x y = x ∨ rmax x y = y))
    (n : ℕ) (nx pv : ℕ → ℕ) (hlast : nx n = 0)
    (hnext : ∀ k q, k + Nat.succ q = n → nx k = Nat.succ k)
    (hprev : ∀ k, (∃ q, k + q = n) → pv (nx k) = k)
    (g lam : R) (r m e v p c : ℕ → R) (hg : ¬ le g one) (hlam : le zero lam)
    (hcell : ∀ k, (∃ q, k + q = n) → ¬ le (r k) zero ∧ ¬ le (p k) zero ∧
      mul (r k) (v k) = m k ∧ p k = mul (sub g one) (sub (e k) (mul (mul (m k) (v k)) half)) ∧
      le zero (c k) ∧ mul (r k) (mul (c k) (c k)) = mul g (p k))
    (hcfl : ∀ k, (∃ q, k + q = n) →
      le (mul lam (add (rmax (endR add abs (v (pv k)) (c (pv k))) (endR add abs (v k) (c k)))
        (rmax (endR add abs (v k) (c k)) (endR add abs (v (nx k)) (c (nx k)))))) (add one one))
    (i : ℕ) (hi : ∃ q, i + q = n) (r' m' e' : R)
    (hr' : r' = updR half add sub mul lam
      (rmax (endR add abs (v (pv i)) (c (pv i))) (endR add abs (v i) (c i)))
      (rmax (endR add abs (v i) (c i)) (endR add abs (v (nx i)) (c (nx i))))
      (m (pv i)) (m i) (m (nx i)) (r (pv i)) (r i) (r (nx i)))
    (hm' : m' = updR half add sub mul lam
      (rmax (endR add abs (v (pv i)) (c (pv i))) (endR add abs (v i) (c i)))
      (rmax (endR add abs (v i) (c i)) (endR add abs (v (nx i)) (c (nx i))))
      (add (mul (m (pv i)) (v (pv i))) (p (pv i))) (add (mul (m i) (v i)) (p i))
      (add (mul (m (nx i)) (v (nx i))) (p (nx i))) (m (pv i)) (m i) (m (nx i)))
    (he' : e' = updR half add sub mul lam
      (rmax (endR add abs (v (pv i)) (c (pv i))) (endR add abs (v i) (c i)))
      (rmax (endR add abs (v i) (c i)) (endR add abs (v (nx i)) (c (nx i))))
      (mul (add (e (pv i)) (p (pv i))) (v (pv i))) (mul (add (e i) (p i)) (v i))
      (mul (add (e (nx i)) (p (nx i))) (v (nx i))) (e (pv i)) (e i) (e (nx i))) :
    ¬ le r' zero ∧ ∀ v', mul r' v' = m' →
      ¬ le (mul (sub g one) (sub e' (mul (mul m' v') half))) zero := by
  obtain ⟨φ, ψ, I⟩ := iso_of_bare R zero one add mul neg le add_assoc add_comm add_zero add_neg
    mul_assoc mul_comm mul_one mul_add zero_ne_one inv le_refl le_trans le_antisymm le_total
    add_le_add mul_nonneg lub
  have hg' : 1 < φ g := by
    rw [I.map_le, I.map_one] at hg
    exact not_le.1 hg
  let G := CFDLean.Periodic.zmodGrid (n + 1)
  have hin (j : ZMod (n + 1)) : ∃ q, j.val + q = n :=
    ⟨n - j.val, by have := j.val_lt; omega⟩
  have hnx (j : ZMod (n + 1)) : (G.next j).val = nx j.val := by
    have hj := j.val_lt
    rw [val_next]
    rcases Nat.lt_or_ge j.val n with h | h
    · rw [Nat.mod_eq_of_lt (by omega), hnext j.val (n - j.val - 1) (by omega)]
    · have : j.val = n := by omega
      rw [this, Nat.mod_self, hlast]
  have hpv (j : ZMod (n + 1)) : (G.prev j).val = pv j.val := by
    have h := hnx (G.prev j)
    rw [CFDLean.Periodic.Grid.next_prev] at h
    rw [h, hprev _ (hin _)]
  let U : ZMod (n + 1) → CFDLean.Conservative 1 := fun j => cons (φ (r j.val)) (φ (m j.val)) (φ (e j.val))
  have hr0 (j : ZMod (n + 1)) : 0 < φ (r j.val) := pos_of I (hcell _ (hin j)).1
  have hpr (j : ZMod (n + 1)) := prim_real I hsub hhalf (hcell _ (hin j)).2.2
  have hU (j : ZMod (n + 1)) : (U j).Admissible (φ g) :=
    ⟨hr0 j, by rw [pressure_real (hr0 j).ne' (hpr j).1 (hpr j).2.1]; exact pos_of I (hcell _ (hin j)).2.1⟩
  have hE (j : ZMod (n + 1)) : CFDLean.Euler1D.endpointSpeed (φ g) (CFDLean.Euler1D.encode (U j)) =
      φ (endR add abs (v j.val) (c j.val)) := by
    rw [speed_real (hr0 j) (hpr j).1 (hpr j).2.1 (hpr j).2.2.1 (hpr j).2.2.2, endR, I.map_add, I.map_abs habs]
  have hS (j k : ZMod (n + 1)) : CFDLean.Euler1D.speed (φ g) (CFDLean.Euler1D.encode (U j))
      (CFDLean.Euler1D.encode (U k)) =
      φ (rmax (endR add abs (v j.val) (c j.val)) (endR add abs (v k.val) (c k.val))) := by
    rw [CFDLean.Euler1D.speed, hE, hE, I.map_max hmax]
  have hF (j : ZMod (n + 1)) := flux_real (hr0 j).ne' (hpr j).1 (hpr j).2.1
  have hcfl' (j : ZMod (n + 1)) : φ lam * (CFDLean.Euler1D.rightSpeed (φ g) U (G.prev j) +
      CFDLean.Euler1D.rightSpeed (φ g) U j) ≤ 2 * 1 := by
    have h := (I.map_le _ _).1 (hcfl j.val (hin j))
    rw [I.map_mul, I.map_add, I.map_add, I.map_one, ← hpv, ← hnx, ← hS, ← hS] at h
    have e1 : CFDLean.Euler1D.rightSpeed (φ g) U (G.prev j) =
        CFDLean.Euler1D.speed (φ g) (CFDLean.Euler1D.encode (U (G.prev j))) (CFDLean.Euler1D.encode (U j)) := by
      change CFDLean.Euler1D.speed (φ g) _ (CFDLean.Euler1D.encode (U (G.next (G.prev j)))) = _
      rw [CFDLean.Periodic.Grid.next_prev]
    have e2 : CFDLean.Euler1D.rightSpeed (φ g) U j =
        CFDLean.Euler1D.speed (φ g) (CFDLean.Euler1D.encode (U j)) (CFDLean.Euler1D.encode (U (G.next j))) := rfl
    rw [e1, e2]
    linarith
  have hlam' : 0 ≤ φ lam := by
    have := (I.map_le _ _).1 hlam
    rwa [I.map_zero] at this
  let z : ZMod (n + 1) := (i : ZMod (n + 1))
  have hz : z.val = i := ZMod.val_natCast_of_lt (by obtain ⟨q, hq⟩ := hi; omega)
  have key := CFDLean.Euler1D.step_admissible (N := n + 1) (φ g) 1 (φ lam) hg' one_pos hlam' U hU hcfl' z
  have hstep : CFDLean.Euler1D.step (φ g) 1 (φ lam) U z = cons (φ r') (φ m') (φ e') := by
    have hv : CFDLean.FV1D.step G (CFDLean.Euler1D.flux (φ g)) (CFDLean.Euler1D.speed (φ g)) 1 (φ lam)
        (fun j => CFDLean.Euler1D.encode (U j)) z = ![φ r', φ m', φ e'] := by
      funext k
      simp only [CFDLean.FV1D.step, CFDLean.FV1D.face, CFDLean.Periodic.Grid.next_prev, hS,
        show ∀ j, CFDLean.Euler1D.flux (φ g) (CFDLean.Euler1D.encode (U j)) = _ from hF, hnx, hpv, hz,
        Pi.sub_apply, Pi.add_apply, Pi.smul_apply, smul_eq_mul]
      fin_cases k
      · simp [hr', updR, I.map_sub hsub, I.map_mul, map_faceR I hsub hhalf, CFDLean.Euler1D.encode, U, cons, hnx, hpv, hz]
      · simp [hm', updR, I.map_sub hsub, I.map_mul, I.map_add, map_faceR I hsub hhalf, CFDLean.Euler1D.encode, U, cons, hnx, hpv, hz]
      · simp [he', updR, I.map_sub hsub, I.map_mul, I.map_add, map_faceR I hsub hhalf, CFDLean.Euler1D.encode, U, cons, hnx, hpv, hz]
    change CFDLean.Euler1D.decode (CFDLean.FV1D.step G _ _ 1 (φ lam) _ z) = _
    rw [hv]
    rfl
  rw [hstep] at key
  have hrp : 0 < φ r' := key.1
  refine ⟨of_pos I hrp, fun v' hv' => of_pos I ?_⟩
  have h1 : φ r' * φ v' = φ m' := by rw [← I.map_mul, hv']
  have hP := pressure_real (g := φ g) (e := φ e') hrp.ne' h1 rfl
  have hq := key.2
  rw [hP] at hq
  simpa only [I.map_mul, I.map_sub hsub, I.map_one, I.map_half hhalf] using hq

end CFDEulerBridge
