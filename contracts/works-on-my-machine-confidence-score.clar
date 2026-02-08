;; title: works-on-my-machine-confidence-score
;; version: 1.0.0
;; summary: Tracks developer confidence levels before production reality strikes
;; description: This contract monitors the hubris-to-reality ratio as developers
;;              encounter production obstacles like env vars, SSL certs, and firewalls.

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-SCORE (err u101))
(define-constant ERR-RECORD-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-OBSTACLE (err u104))
(define-constant ERR-INVALID-RECOVERY (err u105))

(define-constant MAX-CONFIDENCE u100)
(define-constant MIN-CONFIDENCE u0)
(define-constant INITIAL-CONFIDENCE u95)
(define-constant OBSTACLE-PENALTY u10)
(define-constant RECOVERY-BONUS u5)

;; Data Variables
(define-data-var total-developers uint u0)
(define-data-var total-obstacles-logged uint u0)
(define-data-var total-recoveries uint u0)
(define-data-var global-average-confidence uint INITIAL-CONFIDENCE)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map developer-records
  principal
  {
    confidence-score: uint,
    obstacles-encountered: uint,
    recoveries-completed: uint,
    last-update-height: uint,
    notes: (string-utf8 256),
    is-active: bool
  }
)

(define-map obstacle-history
  { developer: principal, obstacle-id: uint }
  {
    obstacle-type: (string-utf8 128),
    impact-severity: uint,
    stacks-block-height: uint,
    resolved: bool
  }
)

(define-map developer-obstacle-count principal uint)

;; Private Functions

(define-private (calculate-hubris-ratio (confidence uint) (obstacles uint))
  (if (is-eq obstacles u0)
    confidence
    (/ (* confidence u100) (+ obstacles u1))
  )
)

(define-private (clamp-score (score uint))
  (if (> score MAX-CONFIDENCE)
    MAX-CONFIDENCE
    (if (< score MIN-CONFIDENCE)
      MIN-CONFIDENCE
      score
    )
  )
)

(define-private (update-global-average)
  (let
    (
      (total-devs (var-get total-developers))
      (current-avg (var-get global-average-confidence))
    )
    (if (> total-devs u0)
      (var-set global-average-confidence (/ current-avg u2))
      true
    )
  )
)

;; Public Functions

(define-public (initialize-developer)
  (let
    (
      (existing-record (map-get? developer-records tx-sender))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-none existing-record) ERR-ALREADY-EXISTS)
    
    (map-set developer-records tx-sender {
      confidence-score: INITIAL-CONFIDENCE,
      obstacles-encountered: u0,
      recoveries-completed: u0,
      last-update-height: stacks-block-height,
      notes: u"Confident and ready for production!",
      is-active: true
    })
    
    (map-set developer-obstacle-count tx-sender u0)
    (var-set total-developers (+ (var-get total-developers) u1))
    
    (ok true)
  )
)

(define-public (log-obstacle (obstacle-description (string-utf8 128)))
  (let
    (
      (record (unwrap! (map-get? developer-records tx-sender) ERR-RECORD-NOT-FOUND))
      (current-obstacles (get obstacles-encountered record))
      (current-confidence (get confidence-score record))
      (obstacle-count (default-to u0 (map-get? developer-obstacle-count tx-sender)))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len obstacle-description) u0) ERR-INVALID-OBSTACLE)
    (asserts! (get is-active record) ERR-NOT-AUTHORIZED)
    
    ;; Calculate new confidence after obstacle
    (let
      (
        (new-confidence (clamp-score (- current-confidence OBSTACLE-PENALTY)))
        (new-obstacle-count (+ current-obstacles u1))
      )
      
      ;; Update developer record
      (map-set developer-records tx-sender (merge record {
        confidence-score: new-confidence,
        obstacles-encountered: new-obstacle-count,
        last-update-height: stacks-block-height
      }))
      
      ;; Log obstacle in history
      (map-set obstacle-history 
        { developer: tx-sender, obstacle-id: obstacle-count }
        {
          obstacle-type: obstacle-description,
          impact-severity: OBSTACLE-PENALTY,
          stacks-block-height: stacks-block-height,
          resolved: false
        }
      )
      
      (map-set developer-obstacle-count tx-sender (+ obstacle-count u1))
      (var-set total-obstacles-logged (+ (var-get total-obstacles-logged) u1))
      
      (ok new-confidence)
    )
  )
)

(define-public (record-recovery (obstacle-id uint))
  (let
    (
      (record (unwrap! (map-get? developer-records tx-sender) ERR-RECORD-NOT-FOUND))
      (obstacle (unwrap! (map-get? obstacle-history { developer: tx-sender, obstacle-id: obstacle-id }) ERR-INVALID-RECOVERY))
      (current-confidence (get confidence-score record))
      (current-recoveries (get recoveries-completed record))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get resolved obstacle)) ERR-INVALID-RECOVERY)
    
    ;; Update confidence with recovery bonus
    (let
      (
        (new-confidence (clamp-score (+ current-confidence RECOVERY-BONUS)))
      )
      
      (map-set developer-records tx-sender (merge record {
        confidence-score: new-confidence,
        recoveries-completed: (+ current-recoveries u1),
        last-update-height: stacks-block-height
      }))
      
      (map-set obstacle-history 
        { developer: tx-sender, obstacle-id: obstacle-id }
        (merge obstacle { resolved: true })
      )
      
      (var-set total-recoveries (+ (var-get total-recoveries) u1))
      
      (ok new-confidence)
    )
  )
)

(define-public (update-notes (new-notes (string-utf8 256)))
  (let
    (
      (record (unwrap! (map-get? developer-records tx-sender) ERR-RECORD-NOT-FOUND))
    )
    (asserts! (get is-active record) ERR-NOT-AUTHORIZED)
    
    (map-set developer-records tx-sender (merge record {
      notes: new-notes,
      last-update-height: stacks-block-height
    }))
    
    (ok true)
  )
)

(define-public (deactivate-record)
  (let
    (
      (record (unwrap! (map-get? developer-records tx-sender) ERR-RECORD-NOT-FOUND))
    )
    (asserts! (get is-active record) ERR-NOT-AUTHORIZED)
    
    (map-set developer-records tx-sender (merge record {
      is-active: false,
      last-update-height: stacks-block-height
    }))
    
    (ok true)
  )
)

(define-public (reactivate-record)
  (let
    (
      (record (unwrap! (map-get? developer-records tx-sender) ERR-RECORD-NOT-FOUND))
    )
    (asserts! (not (get is-active record)) ERR-NOT-AUTHORIZED)
    
    (map-set developer-records tx-sender (merge record {
      is-active: true,
      last-update-height: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Admin Functions
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-confidence-score (developer principal))
  (let
    (
      (record (map-get? developer-records developer))
    )
    (match record
      found (ok (get confidence-score found))
      ERR-RECORD-NOT-FOUND
    )
  )
)

(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-records developer)
)

(define-read-only (get-obstacle-details (developer principal) (obstacle-id uint))
  (map-get? obstacle-history { developer: developer, obstacle-id: obstacle-id })
)

(define-read-only (get-hubris-ratio (developer principal))
  (let
    (
      (record (unwrap! (map-get? developer-records developer) ERR-RECORD-NOT-FOUND))
    )
    (ok (calculate-hubris-ratio 
      (get confidence-score record)
      (get obstacles-encountered record)
    ))
  )
)

(define-read-only (get-total-developers)
  (ok (var-get total-developers))
)

(define-read-only (get-total-obstacles)
  (ok (var-get total-obstacles-logged))
)

(define-read-only (get-total-recoveries)
  (ok (var-get total-recoveries))
)

(define-read-only (get-global-average)
  (ok (var-get global-average-confidence))
)

(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

(define-read-only (get-developer-obstacle-count (developer principal))
  (ok (default-to u0 (map-get? developer-obstacle-count developer)))
)
