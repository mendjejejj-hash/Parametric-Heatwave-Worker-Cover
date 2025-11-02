;; title: policy-and-roster
;; version: 1.0
;; summary: Covers registered crews by site and shift
;; description: Manages worker registration, site management, and policy administration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-registered (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-inactive (err u204))
(define-constant err-invalid-data (err u205))

;; Data Variables
(define-data-var site-counter uint u0)
(define-data-var shift-counter uint u0)
(define-data-var worker-counter uint u0)
(define-data-var policy-counter uint u0)
(define-data-var authorized-managers (list 10 principal) (list))

;; Data Maps

;; Site information
(define-map sites
  { site-id: uint }
  {
    name: (string-ascii 50),
    location: (string-ascii 100),
    active: bool,
    created-at: uint,
    manager: principal
  }
)

;; Shift information
(define-map shifts
  { shift-id: uint }
  {
    name: (string-ascii 30),
    start-time: uint,    ;; Hour of day (0-23)
    end-time: uint,      ;; Hour of day (0-23)
    active: bool
  }
)

;; Worker registration
(define-map workers
  { worker-id: uint }
  {
    address: principal,
    site-id: uint,
    shift-id: uint,
    registered-at: uint,
    active: bool
  }
)

;; Worker address to ID mapping
(define-map worker-address-to-id
  { address: principal }
  { worker-id: uint }
)

;; Site roster - workers by site and shift
(define-map site-roster
  { site-id: uint, shift-id: uint, worker-id: uint }
  { active: bool }
)

;; Policy information
(define-map policies
  { policy-id: uint }
  {
    site-id: uint,
    coverage-amount: uint,      ;; Base payout amount
    premium-rate: uint,          ;; Premium per worker
    max-payout: uint,            ;; Maximum payout per event
    active: bool,
    created-at: uint
  }
)

;; Site to policy mapping
(define-map site-policy
  { site-id: uint }
  { policy-id: uint }
)

;; Worker count by site and shift
(define-map roster-count
  { site-id: uint, shift-id: uint }
  { count: uint }
)

;; Private Functions

;; Check if principal is authorized manager
(define-private (is-manager (caller principal))
  (or
    (is-eq caller contract-owner)
    (is-some (index-of (var-get authorized-managers) caller))
  )
)

;; Increment worker count for site/shift
(define-private (increment-roster-count (site-id uint) (shift-id uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? roster-count { site-id: site-id, shift-id: shift-id })))
      (new-count (+ (get count current-count) u1))
    )
    (map-set roster-count
      { site-id: site-id, shift-id: shift-id }
      { count: new-count }
    )
    new-count
  )
)

;; Decrement worker count for site/shift
(define-private (decrement-roster-count (site-id uint) (shift-id uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? roster-count { site-id: site-id, shift-id: shift-id })))
      (current-val (get count current-count))
      (new-count (if (> current-val u0) (- current-val u1) u0))
    )
    (map-set roster-count
      { site-id: site-id, shift-id: shift-id }
      { count: new-count }
    )
    new-count
  )
)

;; Public Functions

;; Create a new work site
(define-public (create-site (name (string-ascii 50)) (location (string-ascii 100)))
  (let
    (
      (site-id (+ (var-get site-counter) u1))
    )
    (asserts! (is-manager tx-sender) err-unauthorized)
    
    (map-set sites
      { site-id: site-id }
      {
        name: name,
        location: location,
        active: true,
        created-at: stacks-block-height,
        manager: tx-sender
      }
    )
    
    (var-set site-counter site-id)
    (ok site-id)
  )
)

;; Create a new shift
(define-public (create-shift (name (string-ascii 30)) (start-time uint) (end-time uint))
  (let
    (
      (shift-id (+ (var-get shift-counter) u1))
    )
    (asserts! (is-manager tx-sender) err-unauthorized)
    (asserts! (and (< start-time u24) (< end-time u24)) err-invalid-data)
    
    (map-set shifts
      { shift-id: shift-id }
      {
        name: name,
        start-time: start-time,
        end-time: end-time,
        active: true
      }
    )
    
    (var-set shift-counter shift-id)
    (ok shift-id)
  )
)

;; Register a worker
(define-public (register-worker (worker-address principal) (site-id uint) (shift-id uint))
  (let
    (
      (worker-id (+ (var-get worker-counter) u1))
      (existing-worker (map-get? worker-address-to-id { address: worker-address }))
    )
    (asserts! (is-manager tx-sender) err-unauthorized)
    (asserts! (is-none existing-worker) err-already-registered)
    
    ;; Verify site and shift exist and are active
    (asserts! (is-some (map-get? sites { site-id: site-id })) err-not-found)
    (asserts! (is-some (map-get? shifts { shift-id: shift-id })) err-not-found)
    
    ;; Register worker
    (map-set workers
      { worker-id: worker-id }
      {
        address: worker-address,
        site-id: site-id,
        shift-id: shift-id,
        registered-at: stacks-block-height,
        active: true
      }
    )
    
    ;; Map address to ID
    (map-set worker-address-to-id
      { address: worker-address }
      { worker-id: worker-id }
    )
    
    ;; Add to roster
    (map-set site-roster
      { site-id: site-id, shift-id: shift-id, worker-id: worker-id }
      { active: true }
    )
    
    ;; Update count
    (increment-roster-count site-id shift-id)
    
    (var-set worker-counter worker-id)
    (ok worker-id)
  )
)

;; Deactivate a worker
(define-public (deactivate-worker (worker-id uint))
  (let
    (
      (worker-data (unwrap! (map-get? workers { worker-id: worker-id }) err-not-found))
    )
    (asserts! (is-manager tx-sender) err-unauthorized)
    
    (map-set workers
      { worker-id: worker-id }
      (merge worker-data { active: false })
    )
    
    ;; Update roster
    (map-set site-roster
      { site-id: (get site-id worker-data), shift-id: (get shift-id worker-data), worker-id: worker-id }
      { active: false }
    )
    
    ;; Update count
    (decrement-roster-count (get site-id worker-data) (get shift-id worker-data))
    
    (ok true)
  )
)

;; Create a policy for a site
(define-public (create-policy (site-id uint) (coverage-amount uint) (premium-rate uint) (max-payout uint))
  (let
    (
      (policy-id (+ (var-get policy-counter) u1))
    )
    (asserts! (is-manager tx-sender) err-unauthorized)
    (asserts! (is-some (map-get? sites { site-id: site-id })) err-not-found)
    
    (map-set policies
      { policy-id: policy-id }
      {
        site-id: site-id,
        coverage-amount: coverage-amount,
        premium-rate: premium-rate,
        max-payout: max-payout,
        active: true,
        created-at: stacks-block-height
      }
    )
    
    (map-set site-policy
      { site-id: site-id }
      { policy-id: policy-id }
    )
    
    (var-set policy-counter policy-id)
    (ok policy-id)
  )
)

;; Add authorized manager
(define-public (add-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set authorized-managers (unwrap-panic (as-max-len? (append (var-get authorized-managers) manager) u10)))
    (ok true)
  )
)

;; Read-only Functions

;; Get site information
(define-read-only (get-site (site-id uint))
  (ok (map-get? sites { site-id: site-id }))
)

;; Get shift information
(define-read-only (get-shift (shift-id uint))
  (ok (map-get? shifts { shift-id: shift-id }))
)

;; Get worker information
(define-read-only (get-worker (worker-id uint))
  (ok (map-get? workers { worker-id: worker-id }))
)

;; Get worker by address
(define-read-only (get-worker-by-address (address principal))
  (match (map-get? worker-address-to-id { address: address })
    result (ok (map-get? workers { worker-id: (get worker-id result) }))
    (ok none)
  )
)

;; Get policy information
(define-read-only (get-policy (policy-id uint))
  (ok (map-get? policies { policy-id: policy-id }))
)

;; Get policy for a site
(define-read-only (get-site-policy (site-id uint))
  (match (map-get? site-policy { site-id: site-id })
    result (ok (map-get? policies { policy-id: (get policy-id result) }))
    (ok none)
  )
)

;; Get roster count for site and shift
(define-read-only (get-roster-count (site-id uint) (shift-id uint))
  (ok (default-to { count: u0 } (map-get? roster-count { site-id: site-id, shift-id: shift-id })))
)

;; Check if worker is in roster
(define-read-only (is-worker-in-roster (site-id uint) (shift-id uint) (worker-id uint))
  (ok (default-to { active: false } (map-get? site-roster { site-id: site-id, shift-id: shift-id, worker-id: worker-id })))
)

;; Get total counts
(define-read-only (get-site-count)
  (ok (var-get site-counter))
)

(define-read-only (get-worker-count)
  (ok (var-get worker-counter))
)

(define-read-only (get-policy-count)
  (ok (var-get policy-counter))
)

