;; planting-incentives.clar
;; Tokenize volunteer tree planting and maintenance efforts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u500))
(define-constant err-invalid-activity (err u501))
(define-constant err-unauthorized (err u502))
(define-constant err-already-claimed (err u503))
(define-constant err-insufficient-tokens (err u504))
(define-constant err-invalid-amount (err u505))

;; Activity type constants
(define-constant activity-tree-planting u1)
(define-constant activity-watering u2)
(define-constant activity-pruning u3)
(define-constant activity-mulching u4)
(define-constant activity-monitoring u5)
(define-constant activity-education u6)

;; Token rewards per activity
(define-data-var reward-planting uint u1000)
(define-data-var reward-watering uint u100)
(define-data-var reward-pruning uint u300)
(define-data-var reward-mulching uint u200)
(define-data-var reward-monitoring uint u150)
(define-data-var reward-education uint u500)

;; Data Variables
(define-data-var activity-counter uint u0)
(define-data-var incentives-active bool true)
(define-data-var total-tokens-issued uint u0)

;; Data Maps
(define-map volunteer-balances
  { volunteer: principal }
  { 
    token-balance: uint,
    activities-completed: uint,
    trees-planted: uint,
    maintenance-hours: uint,
    reputation-score: uint,
    member-since: uint
  }
)

(define-map activities
  { activity-id: uint }
  {
    volunteer: principal,
    activity-type: uint,
    tree-id: (optional uint),
    location-lat: int,
    location-lon: int,
    tokens-earned: uint,
    verified: bool,
    verifier: (optional principal),
    completed-at: uint,
    notes: (string-ascii 200)
  }
)

(define-map activity-verifiers
  { verifier: principal }
  { authorized: bool, verifications-count: uint }
)

(define-map volunteer-activity-history
  { volunteer: principal, period: uint }
  {
    activities-count: uint,
    tokens-earned: uint,
    trees-planted: uint
  }
)

(define-map leaderboard
  { period: uint, rank: uint }
  { 
    volunteer: principal,
    total-tokens: uint,
    activities: uint
  }
)

(define-map token-redemptions
  { redemption-id: uint }
  {
    volunteer: principal,
    tokens-redeemed: uint,
    reward-type: (string-ascii 50),
    redeemed-at: uint
  }
)

(define-data-var redemption-counter uint u0)

;; Read-only functions
(define-read-only (get-volunteer-balance (volunteer principal))
  (default-to
    { token-balance: u0, activities-completed: u0, trees-planted: u0, 
      maintenance-hours: u0, reputation-score: u0, member-since: u0 }
    (map-get? volunteer-balances { volunteer: volunteer })
  )
)

(define-read-only (get-activity (activity-id uint))
  (map-get? activities { activity-id: activity-id })
)

(define-read-only (get-volunteer-history (volunteer principal) (period uint))
  (default-to
    { activities-count: u0, tokens-earned: u0, trees-planted: u0 }
    (map-get? volunteer-activity-history { volunteer: volunteer, period: period })
  )
)

(define-read-only (is-verifier (verifier principal))
  (default-to
    { authorized: false, verifications-count: u0 }
    (map-get? activity-verifiers { verifier: verifier })
  )
)

(define-read-only (get-leaderboard (period uint) (rank uint))
  (map-get? leaderboard { period: period, rank: rank })
)

(define-read-only (get-activity-counter)
  (var-get activity-counter)
)

(define-read-only (get-total-tokens-issued)
  (var-get total-tokens-issued)
)

(define-read-only (get-reward-rates)
  {
    planting: (var-get reward-planting),
    watering: (var-get reward-watering),
    pruning: (var-get reward-pruning),
    mulching: (var-get reward-mulching),
    monitoring: (var-get reward-monitoring),
    education: (var-get reward-education)
  }
)

(define-read-only (calculate-reward (activity-type uint))
  (if (is-eq activity-type activity-tree-planting)
    (var-get reward-planting)
    (if (is-eq activity-type activity-watering)
      (var-get reward-watering)
      (if (is-eq activity-type activity-pruning)
        (var-get reward-pruning)
        (if (is-eq activity-type activity-mulching)
          (var-get reward-mulching)
          (if (is-eq activity-type activity-monitoring)
            (var-get reward-monitoring)
            (if (is-eq activity-type activity-education)
              (var-get reward-education)
              u0
            )
          )
        )
      )
    )
  )
)

;; Public functions
(define-public (register-activity
  (activity-type uint)
  (tree-id (optional uint))
  (location-lat int)
  (location-lon int)
  (notes (string-ascii 200))
)
  (let
    (
      (new-activity-id (+ (var-get activity-counter) u1))
      (reward-amount (calculate-reward activity-type))
    )
    (asserts! (var-get incentives-active) err-unauthorized)
    (asserts! (and (>= activity-type u1) (<= activity-type u6)) err-invalid-activity)
    
    ;; Record activity
    (map-set activities
      { activity-id: new-activity-id }
      {
        volunteer: tx-sender,
        activity-type: activity-type,
        tree-id: tree-id,
        location-lat: location-lat,
        location-lon: location-lon,
        tokens-earned: reward-amount,
        verified: false,
        verifier: none,
        completed-at: stacks-block-height,
        notes: notes
      }
    )
    
    (var-set activity-counter new-activity-id)
    (ok new-activity-id)
  )
)

(define-public (verify-activity (activity-id uint))
  (let
    (
      (activity (unwrap! (get-activity activity-id) err-invalid-activity))
      (verifier-status (is-verifier tx-sender))
      (volunteer (get volunteer activity))
      (tokens (get tokens-earned activity))
    )
    (asserts! (get authorized verifier-status) err-unauthorized)
    (asserts! (not (get verified activity)) err-already-claimed)
    
    ;; Mark as verified
    (map-set activities
      { activity-id: activity-id }
      (merge activity { verified: true, verifier: (some tx-sender) })
    )
    
    ;; Award tokens to volunteer
    (let
      (
        (vol-data (get-volunteer-balance volunteer))
        (is-planting (is-eq (get activity-type activity) activity-tree-planting))
      )
      (map-set volunteer-balances
        { volunteer: volunteer }
        {
          token-balance: (+ (get token-balance vol-data) tokens),
          activities-completed: (+ (get activities-completed vol-data) u1),
          trees-planted: (if is-planting (+ (get trees-planted vol-data) u1) (get trees-planted vol-data)),
          maintenance-hours: (+ (get maintenance-hours vol-data) u1),
          reputation-score: (calculate-reputation-score (+ (get activities-completed vol-data) u1)),
          member-since: (if (> (get member-since vol-data) u0) (get member-since vol-data) stacks-block-height)
        }
      )
    )
    
    ;; Update verifier stats
    (map-set activity-verifiers
      { verifier: tx-sender }
      { 
        authorized: true, 
        verifications-count: (+ (get verifications-count verifier-status) u1)
      }
    )
    
    (var-set total-tokens-issued (+ (var-get total-tokens-issued) tokens))
    (ok true)
  )
)

(define-public (redeem-tokens
  (token-amount uint)
  (reward-type (string-ascii 50))
)
  (let
    (
      (volunteer-data (get-volunteer-balance tx-sender))
      (current-balance (get token-balance volunteer-data))
      (new-redemption-id (+ (var-get redemption-counter) u1))
    )
    (asserts! (>= current-balance token-amount) err-insufficient-tokens)
    (asserts! (> token-amount u0) err-invalid-amount)
    
    ;; Deduct tokens
    (map-set volunteer-balances
      { volunteer: tx-sender }
      (merge volunteer-data { token-balance: (- current-balance token-amount) })
    )
    
    ;; Record redemption
    (map-set token-redemptions
      { redemption-id: new-redemption-id }
      {
        volunteer: tx-sender,
        tokens-redeemed: token-amount,
        reward-type: reward-type,
        redeemed-at: stacks-block-height
      }
    )
    
    (var-set redemption-counter new-redemption-id)
    (ok new-redemption-id)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-data (get-volunteer-balance tx-sender))
      (recipient-data (get-volunteer-balance recipient))
      (sender-balance (get token-balance sender-data))
    )
    (asserts! (>= sender-balance amount) err-insufficient-tokens)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Deduct from sender
    (map-set volunteer-balances
      { volunteer: tx-sender }
      (merge sender-data { token-balance: (- sender-balance amount) })
    )
    
    ;; Add to recipient
    (map-set volunteer-balances
      { volunteer: recipient }
      (merge recipient-data { token-balance: (+ (get token-balance recipient-data) amount) })
    )
    
    (ok true)
  )
)

;; Admin functions
(define-public (authorize-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set activity-verifiers
      { verifier: verifier }
      { authorized: true, verifications-count: u0 }
    )
    (ok true)
  )
)

(define-public (revoke-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set activity-verifiers
      { verifier: verifier }
      { authorized: false, verifications-count: u0 }
    )
    (ok true)
  )
)

(define-public (update-reward-rates
  (planting uint)
  (watering uint)
  (pruning uint)
  (mulching uint)
  (monitoring uint)
  (education uint)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set reward-planting planting)
    (var-set reward-watering watering)
    (var-set reward-pruning pruning)
    (var-set reward-mulching mulching)
    (var-set reward-monitoring monitoring)
    (var-set reward-education education)
    (ok true)
  )
)

(define-public (toggle-incentives-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set incentives-active (not (var-get incentives-active)))
    (ok (var-get incentives-active))
  )
)

;; Private functions
(define-private (calculate-reputation-score (activities-count uint))
  (let
    (
      (base-score (if (> activities-count u100) u100 activities-count))
      (bonus (if (> activities-count u50) u20 u0))
    )
    (if (> (+ base-score bonus) u100) u100 (+ base-score bonus))
  )
)

;; title: planting-incentives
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

