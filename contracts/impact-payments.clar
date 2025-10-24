;; impact-payments.clar
;; Compensate property owners based on verified ecosystem services

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-insufficient-funds (err u401))
(define-constant err-invalid-payment (err u402))
(define-constant err-payment-exists (err u403))
(define-constant err-unauthorized (err u404))
(define-constant err-payment-not-found (err u405))

;; Data Variables
(define-data-var payment-counter uint u0)
(define-data-var contract-balance uint u0)
(define-data-var payments-active bool true)
(define-data-var min-payment-threshold uint u1000000)  ;; 1 STX minimum

;; Payment rates (microSTX per unit)
(define-data-var rate-co2-per-kg uint u10000)         ;; Rate per kg CO2
(define-data-var rate-pm25-per-kg uint u15000)        ;; Rate per kg PM2.5
(define-data-var rate-cooling-per-hour uint u1000)    ;; Rate per cooling degree-hour
(define-data-var rate-biodiversity-bonus uint u50000) ;; Bonus for high biodiversity

;; Data Maps
(define-map payments
  { payment-id: uint }
  {
    recipient: principal,
    tree-id: uint,
    period: uint,
    co2-payment: uint,
    pm25-payment: uint,
    cooling-payment: uint,
    biodiversity-bonus: uint,
    total-amount: uint,
    paid-at: uint,
    status: (string-ascii 20)
  }
)

(define-map recipient-totals
  { recipient: principal }
  {
    total-received: uint,
    payment-count: uint,
    trees-compensated: uint,
    last-payment: uint
  }
)

(define-map period-payments
  { period: uint }
  {
    total-paid: uint,
    recipient-count: uint,
    average-payment: uint
  }
)

(define-map payment-claims
  { tree-id: uint, period: uint }
  { claimed: bool, payment-id: uint }
)

;; Read-only functions
(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

(define-read-only (get-recipient-totals (recipient principal))
  (default-to
    { total-received: u0, payment-count: u0, trees-compensated: u0, last-payment: u0 }
    (map-get? recipient-totals { recipient: recipient })
  )
)

(define-read-only (get-period-payments (period uint))
  (map-get? period-payments { period: period })
)

(define-read-only (get-payment-claim-status (tree-id uint) (period uint))
  (default-to
    { claimed: false, payment-id: u0 }
    (map-get? payment-claims { tree-id: tree-id, period: period })
  )
)

(define-read-only (get-payment-counter)
  (var-get payment-counter)
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

(define-read-only (get-payment-rates)
  {
    co2-rate: (var-get rate-co2-per-kg),
    pm25-rate: (var-get rate-pm25-per-kg),
    cooling-rate: (var-get rate-cooling-per-hour),
    biodiversity-bonus: (var-get rate-biodiversity-bonus)
  }
)

(define-read-only (is-payments-active)
  (var-get payments-active)
)

(define-read-only (calculate-payment-amount
  (co2-kg uint)
  (pm25-kg uint)
  (cooling-hours uint)
  (biodiversity-score uint)
)
  (let
    (
      (co2-payment (* co2-kg (var-get rate-co2-per-kg)))
      (pm25-payment (* pm25-kg (var-get rate-pm25-per-kg)))
      (cooling-payment (* cooling-hours (var-get rate-cooling-per-hour)))
      (bio-bonus (if (>= biodiversity-score u80) (var-get rate-biodiversity-bonus) u0))
      (total (+ (+ (+ co2-payment pm25-payment) cooling-payment) bio-bonus))
    )
    {
      co2-payment: co2-payment,
      pm25-payment: pm25-payment,
      cooling-payment: cooling-payment,
      biodiversity-bonus: bio-bonus,
      total-amount: total
    }
  )
)

;; Public functions
(define-public (process-payment
  (recipient principal)
  (tree-id uint)
  (period uint)
  (co2-kg uint)
  (pm25-kg uint)
  (cooling-hours uint)
  (biodiversity-score uint)
)
  (let
    (
      (payment-calc (calculate-payment-amount co2-kg pm25-kg cooling-hours biodiversity-score))
      (total-amount (get total-amount payment-calc))
      (new-payment-id (+ (var-get payment-counter) u1))
      (claim-status (get-payment-claim-status tree-id period))
    )
    (asserts! (var-get payments-active) err-unauthorized)
    (asserts! (not (get claimed claim-status)) err-payment-exists)
    (asserts! (>= total-amount (var-get min-payment-threshold)) err-invalid-payment)
    (asserts! (>= (var-get contract-balance) total-amount) err-insufficient-funds)
    
    ;; Record payment
    (map-set payments
      { payment-id: new-payment-id }
      {
        recipient: recipient,
        tree-id: tree-id,
        period: period,
        co2-payment: (get co2-payment payment-calc),
        pm25-payment: (get pm25-payment payment-calc),
        cooling-payment: (get cooling-payment payment-calc),
        biodiversity-bonus: (get biodiversity-bonus payment-calc),
        total-amount: total-amount,
        paid-at: stacks-block-height,
        status: "completed"
      }
    )
    
    ;; Mark as claimed
    (map-set payment-claims
      { tree-id: tree-id, period: period }
      { claimed: true, payment-id: new-payment-id }
    )
    
    ;; Update recipient totals
    (let
      (
        (recipient-data (get-recipient-totals recipient))
      )
      (map-set recipient-totals
        { recipient: recipient }
        {
          total-received: (+ (get total-received recipient-data) total-amount),
          payment-count: (+ (get payment-count recipient-data) u1),
          trees-compensated: (+ (get trees-compensated recipient-data) u1),
          last-payment: stacks-block-height
        }
      )
    )
    
    ;; Update period totals
    (let
      (
        (period-data (default-to
                       { total-paid: u0, recipient-count: u0, average-payment: u0 }
                       (get-period-payments period)))
        (new-total (+ (get total-paid period-data) total-amount))
        (new-count (+ (get recipient-count period-data) u1))
      )
      (map-set period-payments
        { period: period }
        {
          total-paid: new-total,
          recipient-count: new-count,
          average-payment: (/ new-total new-count)
        }
      )
    )
    
    ;; Transfer payment
    (try! (stx-transfer? total-amount (as-contract tx-sender) recipient))
    (var-set contract-balance (- (var-get contract-balance) total-amount))
    (var-set payment-counter new-payment-id)
    
    (ok new-payment-id)
  )
)

(define-public (deposit-funds (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok (var-get contract-balance))
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (var-get contract-balance) amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok (var-get contract-balance))
  )
)

;; Admin functions
(define-public (update-payment-rates
  (co2-rate uint)
  (pm25-rate uint)
  (cooling-rate uint)
  (bio-bonus uint)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set rate-co2-per-kg co2-rate)
    (var-set rate-pm25-per-kg pm25-rate)
    (var-set rate-cooling-per-hour cooling-rate)
    (var-set rate-biodiversity-bonus bio-bonus)
    (ok true)
  )
)

(define-public (update-min-threshold (threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-payment-threshold threshold)
    (ok threshold)
  )
)

(define-public (toggle-payments-status)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set payments-active (not (var-get payments-active)))
    (ok (var-get payments-active))
  )
)

;; title: impact-payments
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

