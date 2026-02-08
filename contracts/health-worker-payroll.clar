;; Village Health Worker Payroll Contract
;; A transparent payment system for field health professionals

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-invalid-hours (err u107))
(define-constant err-payment-failed (err u108))
(define-constant err-contract-paused (err u109))
(define-constant err-invalid-dates (err u110))
(define-constant err-already-paid (err u111))
(define-constant err-not-admin (err u112))
(define-constant err-invalid-wage (err u113))

;; Worker status constants
(define-constant status-active u1)
(define-constant status-suspended u2)
(define-constant status-inactive u3)

;; Data Variables
(define-data-var hourly-wage uint u5000000) ;; 5 STX per hour in micro-STX
(define-data-var total-workers uint u0)
(define-data-var total-payments-made uint u0)
(define-data-var total-amount-disbursed uint u0)
(define-data-var contract-paused bool false)
(define-data-var payment-counter uint u0)
(define-data-var work-period-counter uint u0)

;; Data Maps
(define-map administrators principal bool)

(define-map workers
  principal
  {
    worker-id: uint,
    name: (string-ascii 50),
    village: (string-ascii 50),
    health-center: (string-ascii 50),
    registration-date: uint,
    total-hours-worked: uint,
    total-earned: uint,
    status: uint,
    phone-number: (string-ascii 20),
    specialization: (string-ascii 50)
  }
)

(define-map work-periods
  uint
  {
    worker: principal,
    period-id: uint,
    start-date: uint,
    end-date: uint,
    hours-worked: uint,
    description: (string-ascii 200),
    submitted-at: uint,
    approved: bool,
    approved-by: (optional principal),
    paid: bool
  }
)

(define-map payments
  uint
  {
    payment-id: uint,
    worker: principal,
    work-period-id: uint,
    amount: uint,
    payment-date: uint,
    processed-by: principal,
    payment-method: (string-ascii 20)
  }
)

(define-map worker-payment-history
  { worker: principal, payment-id: uint }
  uint
)

(define-map period-to-worker
  uint
  principal
)

;; Initialize contract owner as administrator
(map-set administrators contract-owner true)

;; Private Functions

(define-private (is-administrator (account principal))
  (default-to false (map-get? administrators account))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

(define-private (calculate-payment (hours uint))
  (* hours (var-get hourly-wage))
)

(define-private (validate-status (status uint))
  (or (is-eq status status-active)
      (or (is-eq status status-suspended)
          (is-eq status status-inactive)))
)

;; Read-Only Functions

(define-read-only (get-worker (worker principal))
  (map-get? workers worker)
)

(define-read-only (get-work-period (period-id uint))
  (map-get? work-periods period-id)
)

(define-read-only (get-payment (payment-id uint))
  (map-get? payments payment-id)
)

(define-read-only (get-hourly-wage)
  (ok (var-get hourly-wage))
)

(define-read-only (get-total-workers)
  (ok (var-get total-workers))
)

(define-read-only (get-total-payments)
  (ok (var-get total-payments-made))
)

(define-read-only (get-total-disbursed)
  (ok (var-get total-amount-disbursed))
)

(define-read-only (is-worker-registered (worker principal))
  (is-some (map-get? workers worker))
)

(define-read-only (is-admin (account principal))
  (ok (is-administrator account))
)

(define-read-only (get-contract-status)
  (ok {
    paused: (var-get contract-paused),
    total-workers: (var-get total-workers),
    total-payments: (var-get total-payments-made),
    total-disbursed: (var-get total-amount-disbursed),
    hourly-wage: (var-get hourly-wage)
  })
)

(define-read-only (get-worker-stats (worker principal))
  (match (map-get? workers worker)
    worker-data (ok {
      total-hours: (get total-hours-worked worker-data),
      total-earned: (get total-earned worker-data),
      status: (get status worker-data)
    })
    (err err-not-found)
  )
)

(define-read-only (calculate-earnings (hours uint))
  (ok (calculate-payment hours))
)

;; Public Functions

(define-public (add-administrator (new-admin principal))
  (begin
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (ok (map-set administrators new-admin true))
  )
)

(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq admin contract-owner)) err-unauthorized)
    (ok (map-delete administrators admin))
  )
)

(define-public (register-worker 
  (worker principal)
  (name (string-ascii 50))
  (village (string-ascii 50))
  (health-center (string-ascii 50))
  (phone (string-ascii 20))
  (specialization (string-ascii 50))
)
  (let
    (
      (new-worker-id (+ (var-get total-workers) u1))
    )
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (not (is-worker-registered worker)) err-already-exists)
    
    (map-set workers worker {
      worker-id: new-worker-id,
      name: name,
      village: village,
      health-center: health-center,
      registration-date: stacks-block-height,
      total-hours-worked: u0,
      total-earned: u0,
      status: status-active,
      phone-number: phone,
      specialization: specialization
    })
    
    (var-set total-workers new-worker-id)
    (ok new-worker-id)
  )
)

(define-public (update-worker-status (worker principal) (new-status uint))
  (let
    (
      (worker-data (unwrap! (map-get? workers worker) err-not-found))
    )
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (validate-status new-status) err-invalid-status)
    
    (ok (map-set workers worker
      (merge worker-data { status: new-status })
    ))
  )
)

(define-public (update-worker-info
  (village (string-ascii 50))
  (health-center (string-ascii 50))
  (phone (string-ascii 20))
)
  (let
    (
      (worker-data (unwrap! (map-get? workers tx-sender) err-not-found))
    )
    (asserts! (is-contract-active) err-contract-paused)
    
    (ok (map-set workers tx-sender
      (merge worker-data {
        village: village,
        health-center: health-center,
        phone-number: phone
      })
    ))
  )
)

(define-public (submit-work-period
  (worker principal)
  (start-date uint)
  (end-date uint)
  (hours uint)
  (description (string-ascii 200))
)
  (let
    (
      (period-id (+ (var-get work-period-counter) u1))
      (worker-data (unwrap! (map-get? workers worker) err-not-found))
    )
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (> hours u0) err-invalid-hours)
    (asserts! (>= end-date start-date) err-invalid-dates)
    (asserts! (is-eq (get status worker-data) status-active) err-invalid-status)
    
    (map-set work-periods period-id {
      worker: worker,
      period-id: period-id,
      start-date: start-date,
      end-date: end-date,
      hours-worked: hours,
      description: description,
      submitted-at: stacks-block-height,
      approved: false,
      approved-by: none,
      paid: false
    })
    
    (map-set period-to-worker period-id worker)
    (var-set work-period-counter period-id)
    (ok period-id)
  )
)

(define-public (approve-work-period (period-id uint))
  (let
    (
      (period-data (unwrap! (map-get? work-periods period-id) err-not-found))
    )
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (not (get approved period-data)) err-already-exists)
    
    (ok (map-set work-periods period-id
      (merge period-data {
        approved: true,
        approved-by: (some tx-sender)
      })
    ))
  )
)

(define-public (process-payment (period-id uint))
  (let
    (
      (period-data (unwrap! (map-get? work-periods period-id) err-not-found))
      (worker (get worker period-data))
      (worker-data (unwrap! (map-get? workers worker) err-not-found))
      (hours (get hours-worked period-data))
      (payment-amount (calculate-payment hours))
      (new-payment-id (+ (var-get payment-counter) u1))
    )
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (is-contract-active) err-contract-paused)
    (asserts! (get approved period-data) err-unauthorized)
    (asserts! (not (get paid period-data)) err-already-paid)
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) payment-amount) err-insufficient-balance)
    
    ;; Transfer payment to worker
    (unwrap! (as-contract (stx-transfer? payment-amount tx-sender worker)) err-payment-failed)
    
    ;; Record payment
    (map-set payments new-payment-id {
      payment-id: new-payment-id,
      worker: worker,
      work-period-id: period-id,
      amount: payment-amount,
      payment-date: stacks-block-height,
      processed-by: tx-sender,
      payment-method: "stx-transfer"
    })
    
    ;; Update work period as paid
    (map-set work-periods period-id
      (merge period-data { paid: true })
    )
    
    ;; Update worker statistics
    (map-set workers worker
      (merge worker-data {
        total-hours-worked: (+ (get total-hours-worked worker-data) hours),
        total-earned: (+ (get total-earned worker-data) payment-amount)
      })
    )
    
    ;; Update payment history
    (map-set worker-payment-history
      { worker: worker, payment-id: new-payment-id }
      payment-amount
    )
    
    ;; Update global counters
    (var-set payment-counter new-payment-id)
    (var-set total-payments-made (+ (var-get total-payments-made) u1))
    (var-set total-amount-disbursed (+ (var-get total-amount-disbursed) payment-amount))
    
    (ok { payment-id: new-payment-id, amount: payment-amount })
  )
)

(define-public (set-hourly-wage (new-wage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-wage u0) err-invalid-wage)
    (var-set hourly-wage new-wage)
    (ok new-wage)
  )
)

(define-public (deposit-funds (amount uint))
  (begin
    (asserts! (is-administrator tx-sender) err-not-admin)
    (asserts! (> amount u0) err-invalid-amount)
    (stx-transfer? amount tx-sender (as-contract tx-sender))
  )
)

(define-public (withdraw-funds (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= (stx-get-balance (as-contract tx-sender)) amount) err-insufficient-balance)
    (as-contract (stx-transfer? amount tx-sender recipient))
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

(define-public (get-contract-balance)
  (ok (stx-get-balance (as-contract tx-sender)))
)

;; title: health-worker-payroll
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

