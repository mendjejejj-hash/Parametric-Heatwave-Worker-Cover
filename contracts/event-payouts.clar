;; title: event-payouts
;; version: 1.0
;; summary: Tiered payouts per exposure duration and severity
;; description: Processes heat events and distributes payouts based on severity and duration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-insufficient-funds (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-invalid-severity (err u304))
(define-constant err-already-processed (err u305))

;; Severity multipliers (in basis points, 100 = 1.0x)
(define-constant severity-multiplier-1 u50)   ;; 0.5x - Caution
(define-constant severity-multiplier-2 u100)  ;; 1.0x - Moderate
(define-constant severity-multiplier-3 u150)  ;; 1.5x - High
(define-constant severity-multiplier-4 u250)  ;; 2.5x - Extreme

;; Duration thresholds (in minutes)
(define-constant duration-short u30)          ;; Up to 30 minutes
(define-constant duration-medium u120)        ;; 30-120 minutes
(define-constant duration-long u240)          ;; 120-240 minutes
;; Above 240 minutes is considered extended

;; Duration multipliers (in basis points)
(define-constant duration-multiplier-short u100)     ;; 1.0x
(define-constant duration-multiplier-medium u125)    ;; 1.25x
(define-constant duration-multiplier-long u150)      ;; 1.5x
(define-constant duration-multiplier-extended u200)  ;; 2.0x

;; Data Variables
(define-data-var event-counter uint u0)
(define-data-var total-payouts-distributed uint u0)
(define-data-var fund-balance uint u0)
(define-data-var authorized-processors (list 10 principal) (list))

;; Data Maps

;; Heat event records
(define-map heat-events
  { event-id: uint }
  {
    site-id: uint,
    severity: uint,          ;; 1-4
    duration: uint,          ;; Minutes
    wbgt-reading: uint,
    affected-workers: uint,
    timestamp: uint,
    processed: bool,
    total-payout: uint
  }
)

;; Worker payout records
(define-map worker-payouts
  { event-id: uint, worker-address: principal }
  {
    amount: uint,
    paid: bool,
    paid-at: uint
  }
)

;; Total payouts per worker
(define-map worker-total-payouts
  { worker-address: principal }
  { total: uint, event-count: uint }
)

;; Site event history
(define-map site-events
  { site-id: uint, event-id: uint }
  { active: bool }
)

;; Fund contributions
(define-map fund-contributions
  { contributor: principal }
  { total-contributed: uint }
)

;; Private Functions

;; Check if principal is authorized processor
(define-private (is-processor (caller principal))
  (or
    (is-eq caller contract-owner)
    (is-some (index-of (var-get authorized-processors) caller))
  )
)

;; Get severity multiplier
(define-private (get-severity-multiplier (severity uint))
  (if (is-eq severity u4)
    severity-multiplier-4
    (if (is-eq severity u3)
      severity-multiplier-3
      (if (is-eq severity u2)
        severity-multiplier-2
        (if (is-eq severity u1)
          severity-multiplier-1
          u0))))
)

;; Get duration multiplier
(define-private (get-duration-multiplier (duration uint))
  (if (> duration duration-long)
    duration-multiplier-extended
    (if (> duration duration-medium)
      duration-multiplier-long
      (if (> duration duration-short)
        duration-multiplier-medium
        duration-multiplier-short)))
)

;; Calculate base payout per worker
(define-private (calculate-payout (base-amount uint) (severity uint) (duration uint))
  (let
    (
      (sev-mult (get-severity-multiplier severity))
      (dur-mult (get-duration-multiplier duration))
      ;; Apply severity multiplier
      (after-severity (/ (* base-amount sev-mult) u100))
      ;; Apply duration multiplier
      (final-amount (/ (* after-severity dur-mult) u100))
    )
    final-amount
  )
)

;; Public Functions

;; Contribute funds to the payout pool
(define-public (contribute-funds (amount uint))
  (let
    (
      (current-contribution (default-to { total-contributed: u0 } (map-get? fund-contributions { contributor: tx-sender })))
      (new-total (+ (get total-contributed current-contribution) amount))
    )
    ;; In a real implementation, this would transfer STX tokens
    ;; For this simplified version, we just track the balance
    (var-set fund-balance (+ (var-get fund-balance) amount))
    
    (map-set fund-contributions
      { contributor: tx-sender }
      { total-contributed: new-total }
    )
    
    (ok amount)
  )
)

;; Process a heat event and calculate payouts
(define-public (process-heat-event (site-id uint) (severity uint) (duration uint) (wbgt-reading uint) (base-coverage uint) (affected-workers uint))
  (let
    (
      (event-id (+ (var-get event-counter) u1))
      (payout-per-worker (calculate-payout base-coverage severity duration))
      (total-payout (* payout-per-worker affected-workers))
    )
    (asserts! (is-processor tx-sender) err-unauthorized)
    (asserts! (and (>= severity u1) (<= severity u4)) err-invalid-severity)
    (asserts! (>= (var-get fund-balance) total-payout) err-insufficient-funds)
    
    ;; Record the event
    (map-set heat-events
      { event-id: event-id }
      {
        site-id: site-id,
        severity: severity,
        duration: duration,
        wbgt-reading: wbgt-reading,
        affected-workers: affected-workers,
        timestamp: stacks-block-height,
        processed: true,
        total-payout: total-payout
      }
    )
    
    ;; Link event to site
    (map-set site-events
      { site-id: site-id, event-id: event-id }
      { active: true }
    )
    
    ;; Update fund balance
    (var-set fund-balance (- (var-get fund-balance) total-payout))
    
    ;; Update totals
    (var-set event-counter event-id)
    (var-set total-payouts-distributed (+ (var-get total-payouts-distributed) total-payout))
    
    (ok { event-id: event-id, payout-per-worker: payout-per-worker, total-payout: total-payout })
  )
)

;; Record individual worker payout
(define-public (record-worker-payout (event-id uint) (worker-address principal) (amount uint))
  (let
    (
      (event-data (unwrap! (map-get? heat-events { event-id: event-id }) err-not-found))
      (worker-totals (default-to { total: u0, event-count: u0 } (map-get? worker-total-payouts { worker-address: worker-address })))
    )
    (asserts! (is-processor tx-sender) err-unauthorized)
    (asserts! (get processed event-data) err-not-found)
    
    ;; Record payout
    (map-set worker-payouts
      { event-id: event-id, worker-address: worker-address }
      {
        amount: amount,
        paid: true,
        paid-at: stacks-block-height
      }
    )
    
    ;; Update worker totals
    (map-set worker-total-payouts
      { worker-address: worker-address }
      {
        total: (+ (get total worker-totals) amount),
        event-count: (+ (get event-count worker-totals) u1)
      }
    )
    
    (ok true)
  )
)

;; Add authorized processor
(define-public (add-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set authorized-processors (unwrap-panic (as-max-len? (append (var-get authorized-processors) processor) u10)))
    (ok true)
  )
)

;; Withdraw funds (owner only, for administrative purposes)
(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (var-get fund-balance) amount) err-insufficient-funds)
    (var-set fund-balance (- (var-get fund-balance) amount))
    (ok amount)
  )
)

;; Read-only Functions

;; Get heat event details
(define-read-only (get-heat-event (event-id uint))
  (ok (map-get? heat-events { event-id: event-id }))
)

;; Get worker payout for specific event
(define-read-only (get-worker-payout (event-id uint) (worker-address principal))
  (ok (map-get? worker-payouts { event-id: event-id, worker-address: worker-address }))
)

;; Get worker total payouts
(define-read-only (get-worker-totals (worker-address principal))
  (ok (default-to { total: u0, event-count: u0 } (map-get? worker-total-payouts { worker-address: worker-address })))
)

;; Get fund balance
(define-read-only (get-fund-balance)
  (ok (var-get fund-balance))
)

;; Get total payouts distributed
(define-read-only (get-total-payouts)
  (ok (var-get total-payouts-distributed))
)

;; Get event count
(define-read-only (get-event-count)
  (ok (var-get event-counter))
)

;; Calculate estimated payout (for planning)
(define-read-only (estimate-payout (base-amount uint) (severity uint) (duration uint) (worker-count uint))
  (ok (* (calculate-payout base-amount severity duration) worker-count))
)

;; Get contribution total for a contributor
(define-read-only (get-contribution (contributor principal))
  (ok (default-to { total-contributed: u0 } (map-get? fund-contributions { contributor: contributor })))
)

;; Check if event exists for site
(define-read-only (check-site-event (site-id uint) (event-id uint))
  (ok (default-to { active: false } (map-get? site-events { site-id: site-id, event-id: event-id })))
)

