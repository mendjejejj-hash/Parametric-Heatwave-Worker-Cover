;; title: wbgt-oracle
;; version: 1.0
;; summary: Calculates WBGT from temperature, humidity, wind speed, and solar radiation
;; description: Oracle contract that stores environmental readings and provides heat stress data

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-data (err u101))
(define-constant err-reading-not-found (err u102))
(define-constant err-unauthorized (err u103))

;; Thresholds for WBGT levels (in tenths of degrees Celsius)
(define-constant wbgt-caution u278)    ;; 27.8C
(define-constant wbgt-moderate u295)   ;; 29.5C
(define-constant wbgt-high u311)       ;; 31.1C
(define-constant wbgt-extreme u322)    ;; 32.2C

;; Data Variables
(define-data-var reading-counter uint u0)
(define-data-var last-reading-id uint u0)
(define-data-var authorized-submitters (list 10 principal) (list))

;; Data Maps
(define-map readings
  { reading-id: uint }
  {
    temperature: uint,        ;; Celsius
    humidity: uint,           ;; Percentage (0-100)
    wind-speed: uint,         ;; m/s
    solar-radiation: uint,    ;; W/m2
    wbgt: uint,              ;; Calculated WBGT in tenths of degrees
    timestamp: uint,
    submitter: principal
  }
)

(define-map site-readings
  { site-id: uint, reading-id: uint }
  { active: bool }
)

(define-map latest-site-reading
  { site-id: uint }
  { reading-id: uint, wbgt: uint, timestamp: uint }
)

;; Private Functions

;; Calculate WBGT using simplified formula
;; WBGT = 0.7 * Twb + 0.2 * Tg + 0.1 * Ta
;; Simplified estimation: accounts for temp, humidity, wind, and solar radiation
(define-private (calculate-wbgt (temp uint) (humidity uint) (wind uint) (solar uint))
  (let
    (
      ;; Base temperature contribution (70%)
      (temp-factor (/ (* temp u70) u100))
      
      ;; Humidity adjustment (increases perceived heat)
      ;; Higher humidity = higher WBGT
      (humidity-adjustment (/ (* humidity temp) u500))
      
      ;; Wind adjustment (decreases perceived heat)
      ;; Higher wind = lower WBGT (capped at reasonable values)
      (wind-reduction (if (> wind u10) u20 (/ (* wind u2) u1)))
      
      ;; Solar radiation adjustment (increases heat stress)
      ;; High solar radiation significantly impacts WBGT
      (solar-adjustment (/ solar u100))
      
      ;; Combined calculation
      (base-wbgt (+ temp-factor humidity-adjustment))
      (adjusted-wbgt (+ base-wbgt solar-adjustment))
      (final-wbgt (if (> adjusted-wbgt wind-reduction)
                     (- adjusted-wbgt wind-reduction)
                     u0))
    )
    final-wbgt
  )
)

;; Determine severity level based on WBGT
(define-private (get-severity-level (wbgt uint))
  (if (>= wbgt wbgt-extreme)
    u4
    (if (>= wbgt wbgt-high)
      u3
      (if (>= wbgt wbgt-moderate)
        u2
        (if (>= wbgt wbgt-caution)
          u1
          u0))))
)

;; Check if principal is authorized to submit readings
(define-private (is-authorized (submitter principal))
  (or
    (is-eq submitter contract-owner)
    (is-some (index-of (var-get authorized-submitters) submitter))
  )
)

;; Helper for filtering principals
(define-private (remove-principal (p principal))
  (not (is-eq p tx-sender))
)

;; Public Functions

;; Submit a new environmental reading and calculate WBGT
(define-public (submit-reading (temperature uint) (humidity uint) (wind-speed uint) (solar-radiation uint) (site-id uint))
  (let
    (
      (reading-id (+ (var-get reading-counter) u1))
      (calculated-wbgt (calculate-wbgt temperature humidity wind-speed solar-radiation))
      (current-time stacks-block-height)
    )
    ;; Validate inputs
    (asserts! (and (<= humidity u100) (> temperature u0)) err-invalid-data)
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    ;; Store the reading
    (map-set readings
      { reading-id: reading-id }
      {
        temperature: temperature,
        humidity: humidity,
        wind-speed: wind-speed,
        solar-radiation: solar-radiation,
        wbgt: calculated-wbgt,
        timestamp: current-time,
        submitter: tx-sender
      }
    )
    
    ;; Link reading to site
    (map-set site-readings
      { site-id: site-id, reading-id: reading-id }
      { active: true }
    )
    
    ;; Update latest reading for site
    (map-set latest-site-reading
      { site-id: site-id }
      { reading-id: reading-id, wbgt: calculated-wbgt, timestamp: current-time }
    )
    
    ;; Update counters
    (var-set reading-counter reading-id)
    (var-set last-reading-id reading-id)
    
    (ok { reading-id: reading-id, wbgt: calculated-wbgt, severity: (get-severity-level calculated-wbgt) })
  )
)

;; Add authorized submitter (owner only)
(define-public (add-authorized-submitter (submitter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set authorized-submitters (unwrap-panic (as-max-len? (append (var-get authorized-submitters) submitter) u10)))
    (ok true)
  )
)

;; Remove authorized submitter (owner only)
(define-public (remove-authorized-submitter (submitter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set authorized-submitters (filter remove-principal (var-get authorized-submitters)))
    (ok true)
  )
)

;; Read-only Functions

;; Get a specific reading by ID
(define-read-only (get-reading (reading-id uint))
  (ok (map-get? readings { reading-id: reading-id }))
)

;; Get latest reading for a site
(define-read-only (get-latest-site-reading (site-id uint))
  (ok (map-get? latest-site-reading { site-id: site-id }))
)

;; Get WBGT value from a reading
(define-read-only (get-wbgt (reading-id uint))
  (match (map-get? readings { reading-id: reading-id })
    reading (ok (get wbgt reading))
    err-reading-not-found
  )
)

;; Get severity level for a specific reading
(define-read-only (get-reading-severity (reading-id uint))
  (match (map-get? readings { reading-id: reading-id })
    reading (ok (get-severity-level (get wbgt reading)))
    err-reading-not-found
  )
)

;; Calculate WBGT without storing (for testing/estimation)
(define-read-only (estimate-wbgt (temperature uint) (humidity uint) (wind-speed uint) (solar-radiation uint))
  (ok (calculate-wbgt temperature humidity wind-speed solar-radiation))
)

;; Get current reading counter
(define-read-only (get-reading-count)
  (ok (var-get reading-counter))
)

;; Check if submitter is authorized
(define-read-only (check-authorization (submitter principal))
  (ok (is-authorized submitter))
)

