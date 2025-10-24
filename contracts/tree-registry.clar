;; tree-registry.clar
;; Catalog tree species, age, health status, and GPS coordinates

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-tree-not-found (err u101))
(define-constant err-invalid-health (err u102))
(define-constant err-tree-exists (err u103))
(define-constant err-invalid-coordinates (err u104))
(define-constant err-unauthorized (err u105))

;; Data Variables
(define-data-var tree-counter uint u0)
(define-data-var platform-paused bool false)

;; Health status constants (0-100 scale)
(define-constant health-excellent u100)
(define-constant health-good u75)
(define-constant health-fair u50)
(define-constant health-poor u25)
(define-constant health-dead u0)

;; Data Maps
(define-map trees
  { tree-id: uint }
  {
    species: (string-ascii 100),
    owner: principal,
    planting-date: uint,
    age-years: uint,
    health-status: uint,
    latitude: int,
    longitude: int,
    height-meters: uint,
    diameter-cm: uint,
    last-inspection: uint,
    active: bool
  }
)

(define-map owner-trees
  { owner: principal }
  { tree-ids: (list 100 uint) }
)

(define-map tree-history
  { tree-id: uint, timestamp: uint }
  {
    health-status: uint,
    inspector: principal,
    notes: (string-ascii 200)
  }
)

;; Read-only functions
(define-read-only (get-tree (tree-id uint))
  (map-get? trees { tree-id: tree-id })
)

(define-read-only (get-tree-counter)
  (var-get tree-counter)
)

(define-read-only (get-owner-trees (owner principal))
  (default-to 
    { tree-ids: (list) }
    (map-get? owner-trees { owner: owner })
  )
)

(define-read-only (get-tree-history (tree-id uint) (timestamp uint))
  (map-get? tree-history { tree-id: tree-id, timestamp: timestamp })
)

(define-read-only (is-platform-paused)
  (var-get platform-paused)
)

(define-read-only (calculate-tree-age (planting-date uint))
  (let
    (
      (current-time stacks-block-height)
      (time-diff (- current-time planting-date))
      ;; Assuming ~4380 blocks per month (avg 10 min blocks)
      (age-years (/ time-diff u52560))
    )
    age-years
  )
)

(define-read-only (validate-coordinates (latitude int) (longitude int))
  (and
    (and (>= latitude -90000000) (<= latitude 90000000))  ;; Latitude range in microdegrees
    (and (>= longitude -180000000) (<= longitude 180000000))  ;; Longitude range in microdegrees
  )
)

;; Public functions
(define-public (register-tree 
  (species (string-ascii 100))
  (planting-date uint)
  (latitude int)
  (longitude int)
  (height-meters uint)
  (diameter-cm uint)
  (health-status uint)
)
  (let
    (
      (new-tree-id (+ (var-get tree-counter) u1))
      (calculated-age (calculate-tree-age planting-date))
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (validate-coordinates latitude longitude) err-invalid-coordinates)
    (asserts! (<= health-status u100) err-invalid-health)
    
    ;; Create tree record
    (map-set trees
      { tree-id: new-tree-id }
      {
        species: species,
        owner: tx-sender,
        planting-date: planting-date,
        age-years: calculated-age,
        health-status: health-status,
        latitude: latitude,
        longitude: longitude,
        height-meters: height-meters,
        diameter-cm: diameter-cm,
        last-inspection: stacks-block-height,
        active: true
      }
    )
    
    ;; Update owner's tree list
    (let
      (
        (current-trees (get tree-ids (get-owner-trees tx-sender)))
        (updated-trees (unwrap! (as-max-len? (append current-trees new-tree-id) u100) err-tree-exists))
      )
      (map-set owner-trees
        { owner: tx-sender }
        { tree-ids: updated-trees }
      )
    )
    
    ;; Record initial inspection
    (map-set tree-history
      { tree-id: new-tree-id, timestamp: stacks-block-height }
      {
        health-status: health-status,
        inspector: tx-sender,
        notes: "Initial registration"
      }
    )
    
    (var-set tree-counter new-tree-id)
    (ok new-tree-id)
  )
)

(define-public (update-tree-health 
  (tree-id uint)
  (new-health-status uint)
  (notes (string-ascii 200))
)
  (let
    (
      (tree (unwrap! (get-tree tree-id) err-tree-not-found))
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-eq tx-sender (get owner tree)) err-unauthorized)
    (asserts! (<= new-health-status u100) err-invalid-health)
    
    ;; Update tree health
    (map-set trees
      { tree-id: tree-id }
      (merge tree {
        health-status: new-health-status,
        last-inspection: stacks-block-height
      })
    )
    
    ;; Record inspection in history
    (map-set tree-history
      { tree-id: tree-id, timestamp: stacks-block-height }
      {
        health-status: new-health-status,
        inspector: tx-sender,
        notes: notes
      }
    )
    
    (ok true)
  )
)

(define-public (update-tree-measurements
  (tree-id uint)
  (height-meters uint)
  (diameter-cm uint)
)
  (let
    (
      (tree (unwrap! (get-tree tree-id) err-tree-not-found))
      (calculated-age (calculate-tree-age (get planting-date tree)))
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-eq tx-sender (get owner tree)) err-unauthorized)
    
    (map-set trees
      { tree-id: tree-id }
      (merge tree {
        height-meters: height-meters,
        diameter-cm: diameter-cm,
        age-years: calculated-age
      })
    )
    
    (ok true)
  )
)

(define-public (deactivate-tree (tree-id uint))
  (let
    (
      (tree (unwrap! (get-tree tree-id) err-tree-not-found))
    )
    (asserts! (is-eq tx-sender (get owner tree)) err-unauthorized)
    
    (map-set trees
      { tree-id: tree-id }
      (merge tree { active: false })
    )
    
    (ok true)
  )
)

(define-public (transfer-tree-ownership
  (tree-id uint)
  (new-owner principal)
)
  (let
    (
      (tree (unwrap! (get-tree tree-id) err-tree-not-found))
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-eq tx-sender (get owner tree)) err-unauthorized)
    
    (map-set trees
      { tree-id: tree-id }
      (merge tree { owner: new-owner })
    )
    
    (ok true)
  )
)

;; Admin functions
(define-public (toggle-platform-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-paused (not (var-get platform-paused)))
    (ok (var-get platform-paused))
  )
)

;; title: tree-registry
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

