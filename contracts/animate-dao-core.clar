;; AnimateDAO - Blockchain Animation Studio DAO
;; A decentralized platform for funding animation projects and distributing profits

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-project-not-active (err u104))
(define-constant err-project-not-funded (err u105))
(define-constant err-already-voted (err u106))
(define-constant err-insufficient-funds (err u107))
(define-constant err-deadline-passed (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-already-claimed (err u110))
(define-constant err-no-contribution (err u111))
(define-constant err-vote-period-ended (err u112))
(define-constant err-funding-target-reached (err u113))
(define-constant err-minimum-not-met (err u114))

;; Treasury fee percentage (5%)
(define-constant treasury-fee u5)
(define-constant fee-denominator u100)

;; Minimum vote threshold (51%)
(define-constant min-vote-threshold u51)

;; Data Variables
(define-data-var next-project-id uint u1)
(define-data-var dao-treasury uint u0)
(define-data-var total-projects-funded uint u0)
(define-data-var total-profits-distributed uint u0)

;; Project status enum values
(define-constant status-proposed u1)
(define-constant status-voting u2)
(define-constant status-approved u3)
(define-constant status-funding u4)
(define-constant status-active u5)
(define-constant status-completed u6)
(define-constant status-cancelled u7)

;; Data Maps
(define-map projects
  { project-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    funding-target: uint,
    funding-raised: uint,
    deadline: uint,
    status: uint,
    votes-for: uint,
    votes-against: uint,
    total-revenue: uint,
    distributed-profits: uint,
    created-at: uint,
    activated-at: uint
  }
)

(define-map contributions
  { project-id: uint, contributor: principal }
  {
    amount: uint,
    timestamp: uint,
    profit-claimed: uint
  }
)

(define-map project-contributors
  { project-id: uint }
  { contributor-count: uint }
)

(define-map votes
  { project-id: uint, voter: principal }
  { vote: bool, timestamp: uint }
)

(define-map user-project-list
  { user: principal, index: uint }
  { project-id: uint }
)

(define-map user-project-count
  { user: principal }
  { count: uint }
)

;; Private Functions

(define-private (calculate-profit-share (contribution uint) (total-raised uint) (revenue uint))
  (if (is-eq total-raised u0)
    u0
    (/ (* contribution revenue) total-raised)
  )
)

(define-private (calculate-treasury-fee (amount uint))
  (/ (* amount treasury-fee) fee-denominator)
)

(define-private (add-to-user-projects (user principal) (project-id uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? user-project-count { user: user })))
      (new-count (+ (get count current-count) u1))
    )
    (map-set user-project-list { user: user, index: (get count current-count) } { project-id: project-id })
    (map-set user-project-count { user: user } { count: new-count })
    true
  )
)

(define-private (increment-contributor-count (project-id uint))
  (let
    (
      (current (default-to { contributor-count: u0 } (map-get? project-contributors { project-id: project-id })))
      (new-count (+ (get contributor-count current) u1))
    )
    (map-set project-contributors { project-id: project-id } { contributor-count: new-count })
    true
  )
)

;; Read-Only Functions

(define-read-only (get-project-details (project-id uint))
  (ok (map-get? projects { project-id: project-id }))
)

(define-read-only (get-contribution (project-id uint) (contributor principal))
  (ok (map-get? contributions { project-id: project-id, contributor: contributor }))
)

(define-read-only (get-vote (project-id uint) (voter principal))
  (ok (map-get? votes { project-id: project-id, voter: voter }))
)

(define-read-only (get-dao-treasury)
  (ok (var-get dao-treasury))
)

(define-read-only (get-total-projects-funded)
  (ok (var-get total-projects-funded))
)

(define-read-only (get-total-profits-distributed)
  (ok (var-get total-profits-distributed))
)

(define-read-only (get-next-project-id)
  (ok (var-get next-project-id))
)

(define-read-only (calculate-user-profit-share (project-id uint) (contributor principal))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (contribution (unwrap! (map-get? contributions { project-id: project-id, contributor: contributor }) err-no-contribution))
      (total-raised (get funding-raised project))
      (total-revenue (get total-revenue project))
      (already-claimed (get profit-claimed contribution))
    )
    (if (is-eq total-raised u0)
      (ok u0)
      (let
        (
          (total-share (calculate-profit-share (get amount contribution) total-raised total-revenue))
          (remaining-share (- total-share already-claimed))
        )
        (ok remaining-share)
      )
    )
  )
)

(define-read-only (get-funding-progress (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (raised (get funding-raised project))
      (target (get funding-target project))
    )
    (if (is-eq target u0)
      (ok u0)
      (ok (/ (* raised u100) target))
    )
  )
)

(define-read-only (get-vote-result (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (votes-for (get votes-for project))
      (votes-against (get votes-against project))
      (total-votes (+ votes-for votes-against))
    )
    (if (is-eq total-votes u0)
      (ok { percentage-for: u0, percentage-against: u0, passed: false })
      (let
        (
          (percentage-for (/ (* votes-for u100) total-votes))
          (percentage-against (/ (* votes-against u100) total-votes))
          (passed (>= percentage-for min-vote-threshold))
        )
        (ok { percentage-for: percentage-for, percentage-against: percentage-against, passed: passed })
      )
    )
  )
)

(define-read-only (is-project-fully-funded (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (ok (>= (get funding-raised project) (get funding-target project)))
  )
)

(define-read-only (get-contributor-count (project-id uint))
  (ok (default-to { contributor-count: u0 } (map-get? project-contributors { project-id: project-id })))
)

(define-read-only (get-user-projects (user principal))
  (ok (default-to { count: u0 } (map-get? user-project-count { user: user })))
)

;; Public Functions

(define-public (propose-project 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (funding-target uint)
    (deadline uint)
  )
  (let
    (
      (project-id (var-get next-project-id))
    )
    (asserts! (> funding-target u0) err-invalid-amount)
    (asserts! (> deadline stacks-block-height) err-deadline-passed)
    
    (map-set projects
      { project-id: project-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        funding-target: funding-target,
        funding-raised: u0,
        deadline: deadline,
        status: status-voting,
        votes-for: u0,
        votes-against: u0,
        total-revenue: u0,
        distributed-profits: u0,
        created-at: stacks-block-height,
        activated-at: u0
      }
    )
    
    (add-to-user-projects tx-sender project-id)
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

(define-public (vote-on-project (project-id uint) (vote-for bool))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (existing-vote (map-get? votes { project-id: project-id, voter: tx-sender }))
    )
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (is-eq (get status project) status-voting) err-invalid-status)
    (asserts! (< stacks-block-height (get deadline project)) err-deadline-passed)
    
    (map-set votes
      { project-id: project-id, voter: tx-sender }
      { vote: vote-for, timestamp: stacks-block-height }
    )
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        votes-for: (if vote-for (+ (get votes-for project) u1) (get votes-for project)),
        votes-against: (if vote-for (get votes-against project) (+ (get votes-against project) u1))
      })
    )
    
    (ok true)
  )
)

(define-public (finalize-voting (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (vote-result (unwrap! (get-vote-result project-id) err-invalid-status))
    )
    (asserts! (is-eq (get status project) status-voting) err-invalid-status)
    (asserts! (>= stacks-block-height (get deadline project)) err-vote-period-ended)
    
    (if (get passed vote-result)
      (begin
        (map-set projects
          { project-id: project-id }
          (merge project { status: status-funding })
        )
        (ok true)
      )
      (begin
        (map-set projects
          { project-id: project-id }
          (merge project { status: status-cancelled })
        )
        (ok false)
      )
    )
  )
)

(define-public (fund-project (project-id uint) (amount uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (existing-contribution (map-get? contributions { project-id: project-id, contributor: tx-sender }))
      (current-amount (match existing-contribution contrib (get amount contrib) u0))
      (new-amount (+ current-amount amount))
      (new-total (+ (get funding-raised project) amount))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (is-eq (get status project) status-funding) err-invalid-status)
    (asserts! (< stacks-block-height (get deadline project)) err-deadline-passed)
    (asserts! (<= new-total (get funding-target project)) err-funding-target-reached)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (if (is-none existing-contribution)
      (increment-contributor-count project-id)
      true
    )
    
    (map-set contributions
      { project-id: project-id, contributor: tx-sender }
      {
        amount: new-amount,
        timestamp: stacks-block-height,
        profit-claimed: u0
      }
    )
    
    (add-to-user-projects tx-sender project-id)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        funding-raised: new-total,
        status: (if (>= new-total (get funding-target project)) status-active status-funding),
        activated-at: (if (>= new-total (get funding-target project)) stacks-block-height (get activated-at project))
      })
    )
    
    (if (>= new-total (get funding-target project))
      (var-set total-projects-funded (+ (var-get total-projects-funded) u1))
      true
    )
    
    (ok new-total)
  )
)

(define-public (report-revenue (project-id uint) (revenue uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator project)) err-owner-only)
    (asserts! (is-eq (get status project) status-active) err-project-not-active)
    (asserts! (> revenue u0) err-invalid-amount)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        total-revenue: (+ (get total-revenue project) revenue)
      })
    )
    
    (ok true)
  )
)

(define-public (claim-profit (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (contribution (unwrap! (map-get? contributions { project-id: project-id, contributor: tx-sender }) err-no-contribution))
      (profit-share (unwrap! (calculate-user-profit-share project-id tx-sender) err-invalid-amount))
    )
    (asserts! (> profit-share u0) err-already-claimed)
    (asserts! (is-eq (get status project) status-active) err-project-not-active)
    
    (let
      (
        (treasury-amount (calculate-treasury-fee profit-share))
        (user-amount (- profit-share treasury-amount))
      )
      (try! (as-contract (stx-transfer? user-amount tx-sender tx-sender)))
      (var-set dao-treasury (+ (var-get dao-treasury) treasury-amount))
      (var-set total-profits-distributed (+ (var-get total-profits-distributed) profit-share))
      
      (map-set contributions
        { project-id: project-id, contributor: tx-sender }
        (merge contribution {
          profit-claimed: (+ (get profit-claimed contribution) profit-share)
        })
      )
      
      (map-set projects
        { project-id: project-id }
        (merge project {
          distributed-profits: (+ (get distributed-profits project) profit-share)
        })
      )
      
      (ok user-amount)
    )
  )
)

(define-public (complete-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator project)) err-owner-only)
    (asserts! (is-eq (get status project) status-active) err-project-not-active)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-completed })
    )
    
    (ok true)
  )
)

(define-public (cancel-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator project)) err-owner-only)
    (asserts! (or 
      (is-eq (get status project) status-voting)
      (is-eq (get status project) status-funding)
    ) err-invalid-status)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: status-cancelled })
    )
    
    (ok true)
  )
)

(define-public (refund-contribution (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (contribution (unwrap! (map-get? contributions { project-id: project-id, contributor: tx-sender }) err-no-contribution))
      (refund-amount (get amount contribution))
    )
    (asserts! (is-eq (get status project) status-cancelled) err-invalid-status)
    (asserts! (> refund-amount u0) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? refund-amount tx-sender tx-sender)))
    
    (map-set contributions
      { project-id: project-id, contributor: tx-sender }
      (merge contribution { amount: u0 })
    )
    
    (ok refund-amount)
  )
)

(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get dao-treasury)) err-insufficient-funds)
    
    (var-set dao-treasury (- (var-get dao-treasury) amount))
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    
    (ok true)
  )
)

;; title: animate-dao-core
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

