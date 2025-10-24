;; benefit-metrics.clar
;; Calculate CO2 removed, PM2.5 filtered, and cooling degree-hours

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-invalid-metric (err u301))
(define-constant err-tree-not-found (err u302))
(define-constant err-calculation-error (err u303))
(define-constant err-invalid-parameters (err u304))

;; Data Variables
(define-data-var metrics-active bool true)
(define-data-var co2-rate-per-tree uint u48)  ;; kg per year base rate
(define-data-var pm25-filter-rate uint u27)   ;; kg per year base rate
(define-data-var cooling-factor uint u100)     ;; cooling degree-hours multiplier

;; Calculation multipliers (scaled by 100)
(define-constant mature-tree-multiplier u150)  ;; 1.5x for mature trees
(define-constant young-tree-multiplier u50)    ;; 0.5x for young trees
(define-constant healthy-multiplier u100)      ;; 1.0x for healthy trees
(define-constant poor-health-multiplier u30)   ;; 0.3x for poor health

;; Data Maps
(define-map tree-benefits
  { tree-id: uint, period: uint }
  {
    co2-removed-kg: uint,
    pm25-filtered-kg: uint,
    cooling-degree-hours: uint,
    biodiversity-score: uint,
    total-value: uint,
    calculated-at: uint
  }
)

(define-map aggregate-metrics
  { owner: principal, period: uint }
  {
    total-co2: uint,
    total-pm25: uint,
    total-cooling: uint,
    tree-count: uint,
    average-biodiversity: uint
  }
)

(define-map benefit-history
  { tree-id: uint }
  { 
    cumulative-co2: uint,
    cumulative-pm25: uint,
    cumulative-cooling: uint,
    periods-tracked: uint
  }
)

(define-map species-coefficients
  { species: (string-ascii 100) }
  {
    co2-coefficient: uint,     ;; 0-200 (multiplier * 100)
    pm25-coefficient: uint,    ;; 0-200
    cooling-coefficient: uint, ;; 0-200
    biodiversity-value: uint   ;; 0-100
  }
)

;; Read-only functions
(define-read-only (get-tree-benefits (tree-id uint) (period uint))
  (map-get? tree-benefits { tree-id: tree-id, period: period })
)

(define-read-only (get-aggregate-metrics (owner principal) (period uint))
  (map-get? aggregate-metrics { owner: owner, period: period })
)

(define-read-only (get-benefit-history (tree-id uint))
  (map-get? benefit-history { tree-id: tree-id })
)

(define-read-only (get-species-coefficients (species (string-ascii 100)))
  (default-to
    { co2-coefficient: u100, pm25-coefficient: u100, cooling-coefficient: u100, biodiversity-value: u50 }
    (map-get? species-coefficients { species: species })
  )
)

(define-read-only (get-base-rates)
  {
    co2-rate: (var-get co2-rate-per-tree),
    pm25-rate: (var-get pm25-filter-rate),
    cooling-factor: (var-get cooling-factor)
  }
)

(define-read-only (is-metrics-active)
  (var-get metrics-active)
)

;; Calculation functions
(define-read-only (calculate-co2-removal 
  (age-years uint)
  (health-status uint)
  (diameter-cm uint)
  (species-coefficient uint)
)
  (let
    (
      (base-rate (var-get co2-rate-per-tree))
      (age-multiplier (get-age-multiplier age-years))
      (health-multiplier (get-health-multiplier health-status))
      (size-factor (get-size-factor diameter-cm))
      (species-factor species-coefficient)
      
      ;; Calculate: base * age * health * size * species / 1000000
      (co2-amount (/ (* (* (* (* base-rate age-multiplier) health-multiplier) size-factor) species-factor) u1000000))
    )
    co2-amount
  )
)

(define-read-only (calculate-pm25-filtration
  (age-years uint)
  (health-status uint)
  (canopy-area-sqm uint)
  (species-coefficient uint)
)
  (let
    (
      (base-rate (var-get pm25-filter-rate))
      (age-multiplier (get-age-multiplier age-years))
      (health-multiplier (get-health-multiplier health-status))
      (canopy-factor (if (> canopy-area-sqm u0) (/ canopy-area-sqm u10) u10))
      (species-factor species-coefficient)
      
      (pm25-amount (/ (* (* (* (* base-rate age-multiplier) health-multiplier) canopy-factor) species-factor) u1000000))
    )
    pm25-amount
  )
)

(define-read-only (calculate-cooling-benefit
  (height-meters uint)
  (canopy-area-sqm uint)
  (avg-temp-celsius int)
)
  (let
    (
      (cooling-base (var-get cooling-factor))
      (height-factor (if (> height-meters u0) height-meters u1))
      (canopy-factor (if (> canopy-area-sqm u0) (/ canopy-area-sqm u10) u1))
      (temp-factor (if (> avg-temp-celsius 2500) u150 u100))  ;; Higher value if temp > 25C
      
      (cooling-hours (/ (* (* (* cooling-base height-factor) canopy-factor) temp-factor) u100))
    )
    cooling-hours
  )
)

(define-read-only (calculate-biodiversity-score
  (species-value uint)
  (age-years uint)
  (health-status uint)
)
  (let
    (
      (age-factor (if (> age-years u10) u100 (if (> age-years u5) u75 u50)))
      (health-factor health-status)
      (species-factor species-value)
      
      (biodiversity (/ (+ (+ species-factor age-factor) health-factor) u3))
    )
    (if (> biodiversity u100) u100 biodiversity)
  )
)

;; Public functions
(define-public (calculate-tree-benefits
  (tree-id uint)
  (species (string-ascii 100))
  (age-years uint)
  (health-status uint)
  (height-meters uint)
  (diameter-cm uint)
  (canopy-area-sqm uint)
  (avg-temp-celsius int)
  (period uint)
)
  (let
    (
      (coeffs (get-species-coefficients species))
      (co2-removed (calculate-co2-removal age-years health-status diameter-cm (get co2-coefficient coeffs)))
      (pm25-filtered (calculate-pm25-filtration age-years health-status canopy-area-sqm (get pm25-coefficient coeffs)))
      (cooling-hours (calculate-cooling-benefit height-meters canopy-area-sqm avg-temp-celsius))
      (bio-score (calculate-biodiversity-score (get biodiversity-value coeffs) age-years health-status))
      (total-val (+ (+ co2-removed pm25-filtered) cooling-hours))
    )
    (asserts! (var-get metrics-active) err-invalid-metric)
    
    ;; Store benefits
    (map-set tree-benefits
      { tree-id: tree-id, period: period }
      {
        co2-removed-kg: co2-removed,
        pm25-filtered-kg: pm25-filtered,
        cooling-degree-hours: cooling-hours,
        biodiversity-score: bio-score,
        total-value: total-val,
        calculated-at: stacks-block-height
      }
    )
    
    ;; Update history
    (let
      (
        (history (default-to 
                   { cumulative-co2: u0, cumulative-pm25: u0, cumulative-cooling: u0, periods-tracked: u0 }
                   (get-benefit-history tree-id)))
      )
      (map-set benefit-history
        { tree-id: tree-id }
        {
          cumulative-co2: (+ (get cumulative-co2 history) co2-removed),
          cumulative-pm25: (+ (get cumulative-pm25 history) pm25-filtered),
          cumulative-cooling: (+ (get cumulative-cooling history) cooling-hours),
          periods-tracked: (+ (get periods-tracked history) u1)
        }
      )
    )
    
    (ok total-val)
  )
)

(define-public (update-aggregate-metrics
  (owner principal)
  (period uint)
  (total-co2 uint)
  (total-pm25 uint)
  (total-cooling uint)
  (tree-count uint)
  (avg-biodiversity uint)
)
  (begin
    (asserts! (var-get metrics-active) err-invalid-metric)
    
    (map-set aggregate-metrics
      { owner: owner, period: period }
      {
        total-co2: total-co2,
        total-pm25: total-pm25,
        total-cooling: total-cooling,
        tree-count: tree-count,
        average-biodiversity: avg-biodiversity
      }
    )
    
    (ok true)
  )
)

(define-public (register-species-coefficients
  (species (string-ascii 100))
  (co2-coeff uint)
  (pm25-coeff uint)
  (cooling-coeff uint)
  (bio-value uint)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (<= co2-coeff u200) (<= pm25-coeff u200)) err-invalid-parameters)
    (asserts! (and (<= cooling-coeff u200) (<= bio-value u100)) err-invalid-parameters)
    
    (map-set species-coefficients
      { species: species }
      {
        co2-coefficient: co2-coeff,
        pm25-coefficient: pm25-coeff,
        cooling-coefficient: cooling-coeff,
        biodiversity-value: bio-value
      }
    )
    
    (ok true)
  )
)

;; Admin functions
(define-public (update-base-rates
  (co2-rate uint)
  (pm25-rate uint)
  (cooling-rate uint)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set co2-rate-per-tree co2-rate)
    (var-set pm25-filter-rate pm25-rate)
    (var-set cooling-factor cooling-rate)
    (ok true)
  )
)

(define-public (toggle-metrics-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set metrics-active (not (var-get metrics-active)))
    (ok (var-get metrics-active))
  )
)

;; Private helper functions
(define-private (get-age-multiplier (age-years uint))
  (if (>= age-years u20)
    mature-tree-multiplier
    (if (>= age-years u5)
      u100
      young-tree-multiplier
    )
  )
)

(define-private (get-health-multiplier (health-status uint))
  (if (>= health-status u75)
    healthy-multiplier
    (if (>= health-status u50)
      u70
      poor-health-multiplier
    )
  )
)

(define-private (get-size-factor (diameter-cm uint))
  (if (> diameter-cm u50)
    u150
    (if (> diameter-cm u20)
      u100
      u60
    )
  )
)

;; title: benefit-metrics
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

