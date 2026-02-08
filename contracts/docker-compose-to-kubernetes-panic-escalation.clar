;; title: docker-compose-to-kubernetes-panic-escalation
;; version: 1.0.0
;; summary: Tracks panic escalation from simple containers to orchestration chaos
;; description: Measures how fast 'simple container' becomes 'Helm charts, Terraform,
;;              and a CNI plugin crisis'

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-PANIC-LEVEL (err u201))
(define-constant ERR-DEPLOYMENT-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-STARTED (err u203))
(define-constant ERR-INVALID-MILESTONE (err u204))
(define-constant ERR-MILESTONE-ALREADY-REACHED (err u205))
(define-constant ERR-PANIC-TOO-LOW (err u206))

(define-constant MAX-PANIC-LEVEL u100)
(define-constant MIN-PANIC-LEVEL u0)
(define-constant INITIAL-PANIC u5)

;; Milestone thresholds
(define-constant DOCKER-COMPOSE-THRESHOLD u10)
(define-constant KUBERNETES-THRESHOLD u25)
(define-constant HELM-THRESHOLD u50)
(define-constant TERRAFORM-THRESHOLD u75)
(define-constant CNI-PLUGIN-CRISIS u95)

;; Panic increments
(define-constant MINOR-PANIC-INCREMENT u5)
(define-constant MODERATE-PANIC-INCREMENT u15)
(define-constant MAJOR-PANIC-INCREMENT u25)
(define-constant CRISIS-PANIC-INCREMENT u40)

;; Data Variables
(define-data-var total-deployments uint u0)
(define-data-var total-escalations uint u0)
(define-data-var total-crisis-events uint u0)
(define-data-var average-time-to-panic uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map deployment-records
  principal
  {
    panic-level: uint,
    escalation-count: uint,
    start-block: uint,
    last-escalation-block: uint,
    current-stage: (string-utf8 64),
    is-in-crisis: bool,
    is-active: bool
  }
)

(define-map milestone-tracker
  { deployer: principal, milestone: (string-utf8 64) }
  {
    reached: bool,
    block-reached: uint,
    panic-at-milestone: uint
  }
)

(define-map escalation-events
  { deployer: principal, event-id: uint }
  {
    reason: (string-utf8 256),
    panic-increment: uint,
    stacks-block-height: uint,
    stage: (string-utf8 64)
  }
)

(define-map deployer-event-count principal uint)

;; Private Functions

(define-private (clamp-panic (panic uint))
  (if (> panic MAX-PANIC-LEVEL)
    MAX-PANIC-LEVEL
    (if (< panic MIN-PANIC-LEVEL)
      MIN-PANIC-LEVEL
      panic
    )
  )
)

(define-private (determine-stage (panic-level uint))
  (if (>= panic-level CNI-PLUGIN-CRISIS)
    u"CNI Plugin Crisis"
    (if (>= panic-level TERRAFORM-THRESHOLD)
      u"Terraform Territory"
      (if (>= panic-level HELM-THRESHOLD)
        u"Helm Chart Hell"
        (if (>= panic-level KUBERNETES-THRESHOLD)
          u"Kubernetes Komplexity"
          (if (>= panic-level DOCKER-COMPOSE-THRESHOLD)
            u"Docker Compose Doubts"
            u"Container Confidence"
          )
        )
      )
    )
  )
)

(define-private (calculate-time-to-panic (start-block uint) (current-block uint))
  (if (>= current-block start-block)
    (- current-block start-block)
    u0
  )
)

(define-private (is-crisis-level (panic uint))
  (>= panic CNI-PLUGIN-CRISIS)
)

;; Public Functions

(define-public (start-deployment)
  (let
    (
      (existing-deployment (map-get? deployment-records tx-sender))
    )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (is-none existing-deployment) ERR-ALREADY-STARTED)
    
    (map-set deployment-records tx-sender {
      panic-level: INITIAL-PANIC,
      escalation-count: u0,
      start-block: stacks-block-height,
      last-escalation-block: stacks-block-height,
      current-stage: u"Container Confidence",
      is-in-crisis: false,
      is-active: true
    })
    
    (map-set deployer-event-count tx-sender u0)
    (var-set total-deployments (+ (var-get total-deployments) u1))
    
    (ok true)
  )
)

(define-public (escalate-panic (reason (string-utf8 256)) (severity uint))
  (let
    (
      (deployment (unwrap! (map-get? deployment-records tx-sender) ERR-DEPLOYMENT-NOT-FOUND))
      (current-panic (get panic-level deployment))
      (event-count (default-to u0 (map-get? deployer-event-count tx-sender)))
    )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active deployment) ERR-NOT-AUTHORIZED)
    (asserts! (<= severity u3) ERR-INVALID-PANIC-LEVEL)
    
    ;; Determine panic increment based on severity
    (let
      (
        (panic-increment 
          (if (is-eq severity u0) MINOR-PANIC-INCREMENT
            (if (is-eq severity u1) MODERATE-PANIC-INCREMENT
              (if (is-eq severity u2) MAJOR-PANIC-INCREMENT
                CRISIS-PANIC-INCREMENT
              )
            )
          )
        )
        (new-panic (clamp-panic (+ current-panic panic-increment)))
        (new-stage (determine-stage new-panic))
        (was-crisis (get is-in-crisis deployment))
        (now-crisis (is-crisis-level new-panic))
      )
      
      ;; Update deployment record
      (map-set deployment-records tx-sender (merge deployment {
        panic-level: new-panic,
        escalation-count: (+ (get escalation-count deployment) u1),
        last-escalation-block: stacks-block-height,
        current-stage: new-stage,
        is-in-crisis: now-crisis
      }))
      
      ;; Log escalation event
      (map-set escalation-events
        { deployer: tx-sender, event-id: event-count }
        {
          reason: reason,
          panic-increment: panic-increment,
          stacks-block-height: stacks-block-height,
          stage: new-stage
        }
      )
      
      (map-set deployer-event-count tx-sender (+ event-count u1))
      (var-set total-escalations (+ (var-get total-escalations) u1))
      
      ;; Track crisis event
      (if (and now-crisis (not was-crisis))
        (var-set total-crisis-events (+ (var-get total-crisis-events) u1))
        true
      )
      
      (ok new-panic)
    )
  )
)

(define-public (reach-milestone (milestone-name (string-utf8 64)))
  (let
    (
      (deployment (unwrap! (map-get? deployment-records tx-sender) ERR-DEPLOYMENT-NOT-FOUND))
      (existing-milestone (map-get? milestone-tracker { deployer: tx-sender, milestone: milestone-name }))
      (current-panic (get panic-level deployment))
    )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active deployment) ERR-NOT-AUTHORIZED)
    (asserts! (is-none existing-milestone) ERR-MILESTONE-ALREADY-REACHED)
    
    (map-set milestone-tracker
      { deployer: tx-sender, milestone: milestone-name }
      {
        reached: true,
        block-reached: stacks-block-height,
        panic-at-milestone: current-panic
      }
    )
    
    (ok true)
  )
)

(define-public (reduce-panic (amount uint))
  (let
    (
      (deployment (unwrap! (map-get? deployment-records tx-sender) ERR-DEPLOYMENT-NOT-FOUND))
      (current-panic (get panic-level deployment))
    )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active deployment) ERR-NOT-AUTHORIZED)
    (asserts! (>= current-panic amount) ERR-PANIC-TOO-LOW)
    
    (let
      (
        (new-panic (clamp-panic (- current-panic amount)))
        (new-stage (determine-stage new-panic))
      )
      
      (map-set deployment-records tx-sender (merge deployment {
        panic-level: new-panic,
        current-stage: new-stage,
        is-in-crisis: (is-crisis-level new-panic),
        last-escalation-block: stacks-block-height
      }))
      
      (ok new-panic)
    )
  )
)

(define-public (complete-deployment)
  (let
    (
      (deployment (unwrap! (map-get? deployment-records tx-sender) ERR-DEPLOYMENT-NOT-FOUND))
    )
    (asserts! (get is-active deployment) ERR-NOT-AUTHORIZED)
    
    (map-set deployment-records tx-sender (merge deployment {
      is-active: false
    }))
    
    (ok true)
  )
)

(define-public (restart-deployment)
  (let
    (
      (deployment (unwrap! (map-get? deployment-records tx-sender) ERR-DEPLOYMENT-NOT-FOUND))
    )
    (asserts! (not (get is-active deployment)) ERR-ALREADY-STARTED)
    
    (map-set deployment-records tx-sender {
      panic-level: INITIAL-PANIC,
      escalation-count: u0,
      start-block: stacks-block-height,
      last-escalation-block: stacks-block-height,
      current-stage: u"Container Confidence",
      is-in-crisis: false,
      is-active: true
    })
    
    (ok true)
  )
)

;; Admin Functions
(define-public (deactivate-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active false)
    (ok true)
  )
)

(define-public (activate-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active true)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-panic-level (deployer principal))
  (let
    (
      (deployment (map-get? deployment-records deployer))
    )
    (match deployment
      found (ok (get panic-level found))
      ERR-DEPLOYMENT-NOT-FOUND
    )
  )
)

(define-read-only (get-deployment-stats (deployer principal))
  (map-get? deployment-records deployer)
)

(define-read-only (get-current-stage (deployer principal))
  (let
    (
      (deployment (map-get? deployment-records deployer))
    )
    (match deployment
      found (ok (get current-stage found))
      ERR-DEPLOYMENT-NOT-FOUND
    )
  )
)

(define-read-only (get-escalation-event (deployer principal) (event-id uint))
  (map-get? escalation-events { deployer: deployer, event-id: event-id })
)

(define-read-only (get-milestone-status (deployer principal) (milestone (string-utf8 64)))
  (map-get? milestone-tracker { deployer: deployer, milestone: milestone })
)

(define-read-only (get-time-to-panic (deployer principal))
  (let
    (
      (deployment (unwrap! (map-get? deployment-records deployer) ERR-DEPLOYMENT-NOT-FOUND))
    )
    (ok (calculate-time-to-panic (get start-block deployment) stacks-block-height))
  )
)

(define-read-only (is-in-crisis (deployer principal))
  (let
    (
      (deployment (map-get? deployment-records deployer))
    )
    (match deployment
      found (ok (get is-in-crisis found))
      ERR-DEPLOYMENT-NOT-FOUND
    )
  )
)

(define-read-only (get-total-deployments)
  (ok (var-get total-deployments))
)

(define-read-only (get-total-escalations)
  (ok (var-get total-escalations))
)

(define-read-only (get-total-crisis-events)
  (ok (var-get total-crisis-events))
)

(define-read-only (get-deployer-event-count (deployer principal))
  (ok (default-to u0 (map-get? deployer-event-count deployer)))
)

(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)
