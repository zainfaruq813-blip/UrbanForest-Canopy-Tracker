;; ecosystem-oracle.clar
;; Air quality sensors, temperature data, and canopy coverage imaging

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-sensor (err u201))
(define-constant err-unauthorized-reporter (err u202))
(define-constant err-invalid-reading (err u203))
(define-constant err-sensor-exists (err u204))
(define-constant err-sensor-not-found (err u205))

;; Data Variables
(define-data-var sensor-counter uint u0)
(define-data-var oracle-active bool true)

;; Sensor type constants
(define-constant sensor-type-air-quality u1)
(define-constant sensor-type-temperature u2)
(define-constant sensor-type-canopy-imaging u3)
(define-constant sensor-type-humidity u4)
(define-constant sensor-type-soil-moisture u5)

;; Data Maps
(define-map sensors
  { sensor-id: uint }
  {
    sensor-type: uint,
    location-lat: int,
    location-lon: int,
    installed-date: uint,
    last-calibration: uint,
    status: bool,
    operator: principal
  }
)

(define-map air-quality-readings
  { sensor-id: uint, timestamp: uint }
  {
    pm25: uint,  ;; Particulate matter 2.5 (ug/m3)
    pm10: uint,  ;; Particulate matter 10 (ug/m3)
    nox: uint,   ;; Nitrogen oxides (ppb)
    o3: uint,    ;; Ozone (ppb)
    co2: uint    ;; Carbon dioxide (ppm)
  }
)

(define-map temperature-readings
  { sensor-id: uint, timestamp: uint }
  {
    temp-celsius: int,  ;; Temperature in Celsius * 100 (for decimals)
    humidity: uint,     ;; Relative humidity percentage
    heat-index: int     ;; Heat index * 100
  }
)

(define-map canopy-coverage
  { sensor-id: uint, timestamp: uint }
  {
    coverage-percentage: uint,  ;; 0-10000 (0.00% to 100.00%)
    canopy-area-sqm: uint,      ;; Square meters
    tree-count: uint,           ;; Number of trees detected
    biomass-estimate: uint      ;; Estimated biomass in kg
  }
)

(define-map authorized-reporters
  { reporter: principal }
  { authorized: bool, sensor-ids: (list 50 uint) }
)

(define-map sensor-metadata
  { sensor-id: uint }
  {
    manufacturer: (string-ascii 50),
    model: (string-ascii 50),
    accuracy-rating: uint,  ;; 0-100
    maintenance-interval: uint  ;; blocks between maintenance
  }
)

;; Read-only functions
(define-read-only (get-sensor (sensor-id uint))
  (map-get? sensors { sensor-id: sensor-id })
)

(define-read-only (get-air-quality-reading (sensor-id uint) (timestamp uint))
  (map-get? air-quality-readings { sensor-id: sensor-id, timestamp: timestamp })
)

(define-read-only (get-temperature-reading (sensor-id uint) (timestamp uint))
  (map-get? temperature-readings { sensor-id: sensor-id, timestamp: timestamp })
)

(define-read-only (get-canopy-coverage-data (sensor-id uint) (timestamp uint))
  (map-get? canopy-coverage { sensor-id: sensor-id, timestamp: timestamp })
)

(define-read-only (is-authorized-reporter (reporter principal))
  (default-to 
    { authorized: false, sensor-ids: (list) }
    (map-get? authorized-reporters { reporter: reporter })
  )
)

(define-read-only (get-sensor-metadata (sensor-id uint))
  (map-get? sensor-metadata { sensor-id: sensor-id })
)

(define-read-only (get-sensor-counter)
  (var-get sensor-counter)
)

(define-read-only (is-oracle-active)
  (var-get oracle-active)
)

(define-read-only (calculate-air-quality-index (pm25 uint) (pm10 uint) (nox uint))
  ;; Simplified AQI calculation
  (let
    (
      (pm25-weight (/ (* pm25 u40) u100))  ;; PM2.5 weighted
      (pm10-weight (/ (* pm10 u30) u100))  ;; PM10 weighted
      (nox-weight (/ (* nox u30) u100))    ;; NOx weighted
      (total-index (+ pm25-weight (+ pm10-weight nox-weight)))
    )
    (if (> total-index u300) u300 total-index)  ;; Cap at 300
  )
)

;; Public functions
(define-public (register-sensor
  (sensor-type uint)
  (location-lat int)
  (location-lon int)
  (manufacturer (string-ascii 50))
  (model (string-ascii 50))
)
  (let
    (
      (new-sensor-id (+ (var-get sensor-counter) u1))
    )
    (asserts! (var-get oracle-active) err-unauthorized-reporter)
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (get authorized (is-authorized-reporter tx-sender))) 
              err-unauthorized-reporter)
    (asserts! (and (>= sensor-type u1) (<= sensor-type u5)) err-invalid-sensor)
    
    ;; Create sensor record
    (map-set sensors
      { sensor-id: new-sensor-id }
      {
        sensor-type: sensor-type,
        location-lat: location-lat,
        location-lon: location-lon,
        installed-date: stacks-block-height,
        last-calibration: stacks-block-height,
        status: true,
        operator: tx-sender
      }
    )
    
    ;; Add metadata
    (map-set sensor-metadata
      { sensor-id: new-sensor-id }
      {
        manufacturer: manufacturer,
        model: model,
        accuracy-rating: u95,
        maintenance-interval: u4380  ;; ~1 month in blocks
      }
    )
    
    (var-set sensor-counter new-sensor-id)
    (ok new-sensor-id)
  )
)

(define-public (submit-air-quality-reading
  (sensor-id uint)
  (pm25 uint)
  (pm10 uint)
  (nox uint)
  (o3 uint)
  (co2 uint)
)
  (let
    (
      (sensor (unwrap! (get-sensor sensor-id) err-sensor-not-found))
    )
    (asserts! (var-get oracle-active) err-unauthorized-reporter)
    (asserts! (get authorized (is-authorized-reporter tx-sender)) err-unauthorized-reporter)
    (asserts! (is-eq (get sensor-type sensor) sensor-type-air-quality) err-invalid-sensor)
    (asserts! (get status sensor) err-invalid-sensor)
    
    ;; Validate readings are reasonable
    (asserts! (and (<= pm25 u500) (<= pm10 u1000)) err-invalid-reading)
    (asserts! (and (<= nox u500) (<= o3 u300)) err-invalid-reading)
    (asserts! (<= co2 u1000) err-invalid-reading)
    
    (map-set air-quality-readings
      { sensor-id: sensor-id, timestamp: stacks-block-height }
      {
        pm25: pm25,
        pm10: pm10,
        nox: nox,
        o3: o3,
        co2: co2
      }
    )
    
    (ok true)
  )
)

(define-public (submit-temperature-reading
  (sensor-id uint)
  (temp-celsius int)
  (humidity uint)
)
  (let
    (
      (sensor (unwrap! (get-sensor sensor-id) err-sensor-not-found))
      (heat-idx (calculate-heat-index temp-celsius humidity))
    )
    (asserts! (var-get oracle-active) err-unauthorized-reporter)
    (asserts! (get authorized (is-authorized-reporter tx-sender)) err-unauthorized-reporter)
    (asserts! (is-eq (get sensor-type sensor) sensor-type-temperature) err-invalid-sensor)
    (asserts! (get status sensor) err-invalid-sensor)
    
    ;; Validate readings
    (asserts! (and (>= temp-celsius -5000) (<= temp-celsius 6000)) err-invalid-reading)
    (asserts! (<= humidity u100) err-invalid-reading)
    
    (map-set temperature-readings
      { sensor-id: sensor-id, timestamp: stacks-block-height }
      {
        temp-celsius: temp-celsius,
        humidity: humidity,
        heat-index: heat-idx
      }
    )
    
    (ok true)
  )
)

(define-public (submit-canopy-coverage
  (sensor-id uint)
  (coverage-percentage uint)
  (canopy-area-sqm uint)
  (tree-count uint)
  (biomass-estimate uint)
)
  (let
    (
      (sensor (unwrap! (get-sensor sensor-id) err-sensor-not-found))
    )
    (asserts! (var-get oracle-active) err-unauthorized-reporter)
    (asserts! (get authorized (is-authorized-reporter tx-sender)) err-unauthorized-reporter)
    (asserts! (is-eq (get sensor-type sensor) sensor-type-canopy-imaging) err-invalid-sensor)
    (asserts! (get status sensor) err-invalid-sensor)
    (asserts! (<= coverage-percentage u10000) err-invalid-reading)
    
    (map-set canopy-coverage
      { sensor-id: sensor-id, timestamp: stacks-block-height }
      {
        coverage-percentage: coverage-percentage,
        canopy-area-sqm: canopy-area-sqm,
        tree-count: tree-count,
        biomass-estimate: biomass-estimate
      }
    )
    
    (ok true)
  )
)

(define-public (calibrate-sensor (sensor-id uint))
  (let
    (
      (sensor (unwrap! (get-sensor sensor-id) err-sensor-not-found))
    )
    (asserts! (is-eq tx-sender (get operator sensor)) err-unauthorized-reporter)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { last-calibration: stacks-block-height })
    )
    
    (ok true)
  )
)

(define-public (deactivate-sensor (sensor-id uint))
  (let
    (
      (sensor (unwrap! (get-sensor sensor-id) err-sensor-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (is-eq tx-sender (get operator sensor))) 
              err-unauthorized-reporter)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { status: false })
    )
    
    (ok true)
  )
)

;; Admin functions
(define-public (authorize-reporter (reporter principal) (sensor-ids (list 50 uint)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reporters
      { reporter: reporter }
      { authorized: true, sensor-ids: sensor-ids }
    )
    (ok true)
  )
)

(define-public (revoke-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reporters
      { reporter: reporter }
      { authorized: false, sensor-ids: (list) }
    )
    (ok true)
  )
)

(define-public (toggle-oracle-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-active (not (var-get oracle-active)))
    (ok (var-get oracle-active))
  )
)

;; Private functions
(define-private (calculate-heat-index (temp int) (humidity uint))
  ;; Simplified heat index calculation
  (let
    (
      (temp-abs (if (< temp 0) (- 0 temp) temp))
      (humidity-factor (/ (* humidity (to-uint temp-abs)) u100))
      (heat-index (+ temp (to-int humidity-factor)))
    )
    heat-index
  )
)

;; title: ecosystem-oracle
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

