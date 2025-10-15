;; Research Revenue Distributor Contract
;; Distribute payments to genetic data contributors, calculate data value based on research usage,
;; manage pharma licensing fees, track breakthrough discoveries, and reward data providers

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u201))
(define-constant ERR_CONTRIBUTOR_NOT_FOUND (err u202))
(define-constant ERR_INVALID_AMOUNT (err u203))
(define-constant ERR_INSUFFICIENT_FUNDS (err u204))
(define-constant ERR_PAYMENT_FAILED (err u205))
(define-constant ERR_INVALID_PROJECT (err u206))
(define-constant ERR_ALREADY_CLAIMED (err u207))

;; Revenue tier multipliers
(define-constant TIER_BASIC_MULTIPLIER u100)     ;; 1.0x base rate
(define-constant TIER_PREMIUM_MULTIPLIER u150)   ;; 1.5x base rate  
(define-constant TIER_DISCOVERY_MULTIPLIER u300) ;; 3.0x base rate
(define-constant TIER_BREAKTHROUGH_MULTIPLIER u500) ;; 5.0x base rate

;; Fee percentages (basis points)
(define-constant PLATFORM_FEE_BPS u250)      ;; 2.5%
(define-constant COMPLIANCE_FEE_BPS u100)    ;; 1.0%
(define-constant RESEARCH_POOL_BPS u200)     ;; 2.0%

;; Data structures
(define-map contributors principal {
  total-contributions: uint,
  data-quality-score: uint,
  participation-tier: (string-ascii 20),
  total-earnings: uint,
  last-payout-block: uint,
  active-datasets: uint,
  reputation-score: uint
})

(define-map research-projects uint {
  name: (string-ascii 100),
  funding-amount: uint,
  revenue-pool: uint,
  pharma-license-fees: uint,
  discovery-bonus-pool: uint,
  contributor-count: uint,
  completion-status: (string-ascii 20),
  breakthrough-classification: (string-ascii 50)
})

(define-map data-usage-metrics principal {
  total-access-count: uint,
  unique-project-access: uint,
  data-value-score: uint,
  last-usage-timestamp: uint,
  breakthrough-contributions: uint,
  premium-access-count: uint
})

(define-map revenue-distributions uint {
  project-id: uint,
  contributor: principal,
  base-amount: uint,
  tier-multiplier: uint,
  bonus-amount: uint,
  total-payout: uint,
  distribution-timestamp: uint,
  claimed: bool
})

(define-map pharma-licenses uint {
  licensee: principal,
  project-id: uint,
  license-fee: uint,
  royalty-percentage: uint,
  discovery-share-percentage: uint,
  license-duration: uint,
  execution-timestamp: uint,
  active: bool
})

(define-map breakthrough-discoveries uint {
  project-id: uint,
  discovery-type: (string-ascii 100),
  commercial-value: uint,
  contributor-rewards-pool: uint,
  discovery-timestamp: uint,
  verification-status: bool,
  impact-score: uint
})

;; Variables
(define-data-var next-distribution-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var next-discovery-id uint u1)
(define-data-var total-platform-revenue uint u0)
(define-data-var total-contributor-payouts uint u0)
(define-data-var research-fund-balance uint u0)
(define-data-var treasury-manager principal CONTRACT_OWNER)

;; Contributor management
(define-public (register-contributor (data-quality-score uint) (participation-tier (string-ascii 20)))
  (begin
    (asserts! (is-none (map-get? contributors tx-sender)) ERR_NOT_AUTHORIZED)
    (map-set contributors tx-sender {
      total-contributions: u0,
      data-quality-score: data-quality-score,
      participation-tier: participation-tier,
      total-earnings: u0,
      last-payout-block: block-height,
      active-datasets: u0,
      reputation-score: u100
    })
    (map-set data-usage-metrics tx-sender {
      total-access-count: u0,
      unique-project-access: u0,
      data-value-score: u0,
      last-usage-timestamp: block-height,
      breakthrough-contributions: u0,
      premium-access-count: u0
    })
    (ok true)
  )
)

(define-public (update-contributor-tier (contributor principal) (new-tier (string-ascii 20)) (quality-score uint))
  (let (
    (contributor-data (unwrap! (map-get? contributors contributor) ERR_CONTRIBUTOR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (map-set contributors contributor (merge contributor-data {
      participation-tier: new-tier,
      data-quality-score: quality-score
    }))
    (ok true)
  )
)

;; Project funding and revenue tracking
(define-public (initialize-project-funding (project-id uint) (name (string-ascii 100)) (initial-funding uint))
  (begin
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? research-projects project-id)) ERR_ALREADY_CLAIMED)
    (map-set research-projects project-id {
      name: name,
      funding-amount: initial-funding,
      revenue-pool: u0,
      pharma-license-fees: u0,
      discovery-bonus-pool: u0,
      contributor-count: u0,
      completion-status: "active",
      breakthrough-classification: "standard"
    })
    (ok true)
  )
)

(define-public (add-project-revenue (project-id uint) (revenue-amount uint) (source (string-ascii 50)))
  (let (
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_PROJECT))
    (updated-revenue (+ (get revenue-pool project-data) revenue-amount))
  )
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (map-set research-projects project-id (merge project-data {
      revenue-pool: updated-revenue
    }))
    (var-set total-platform-revenue (+ (var-get total-platform-revenue) revenue-amount))
    (ok true)
  )
)

;; Data usage tracking and valuation
(define-public (track-data-usage (contributor principal) (project-id uint) (usage-type (string-ascii 30)))
  (let (
    (usage-data (unwrap! (map-get? data-usage-metrics contributor) ERR_CONTRIBUTOR_NOT_FOUND))
    (contributor-data (unwrap! (map-get? contributors contributor) ERR_CONTRIBUTOR_NOT_FOUND))
    (value-increment (calculate-usage-value usage-type (get data-quality-score contributor-data)))
  )
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (map-set data-usage-metrics contributor (merge usage-data {
      total-access-count: (+ (get total-access-count usage-data) u1),
      unique-project-access: (+ (get unique-project-access usage-data) u1),
      data-value-score: (+ (get data-value-score usage-data) value-increment),
      last-usage-timestamp: block-height,
      premium-access-count: (+ (get premium-access-count usage-data) (if (is-eq usage-type "premium") u1 u0))
    }))
    (ok value-increment)
  )
)

;; Revenue distribution calculations and payouts
(define-public (calculate-contributor-payout (contributor principal) (project-id uint))
  (let (
    (contributor-data (unwrap! (map-get? contributors contributor) ERR_CONTRIBUTOR_NOT_FOUND))
    (usage-data (unwrap! (map-get? data-usage-metrics contributor) ERR_CONTRIBUTOR_NOT_FOUND))
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_PROJECT))
    (base-amount (calculate-base-payout (get data-value-score usage-data) (get revenue-pool project-data)))
    (tier-multiplier (get-tier-multiplier (get participation-tier contributor-data)))
    (bonus-amount (calculate-breakthrough-bonus contributor project-id))
    (total-payout (+ (* base-amount tier-multiplier) bonus-amount))
    (distribution-id (var-get next-distribution-id))
  )
    (asserts! (> total-payout u0) ERR_INVALID_AMOUNT)
    (map-set revenue-distributions distribution-id {
      project-id: project-id,
      contributor: contributor,
      base-amount: base-amount,
      tier-multiplier: tier-multiplier,
      bonus-amount: bonus-amount,
      total-payout: total-payout,
      distribution-timestamp: block-height,
      claimed: false
    })
    (var-set next-distribution-id (+ distribution-id u1))
    (ok {
      distribution-id: distribution-id,
      total-payout: total-payout,
      breakdown: {
        base: base-amount,
        tier-multiplier: tier-multiplier,
        bonus: bonus-amount
      }
    })
  )
)

(define-public (claim-payout (distribution-id uint))
  (let (
    (distribution-data (unwrap! (map-get? revenue-distributions distribution-id) ERR_INVALID_AMOUNT))
    (contributor-data (unwrap! (map-get? contributors (get contributor distribution-data)) ERR_CONTRIBUTOR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get contributor distribution-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get claimed distribution-data)) ERR_ALREADY_CLAIMED)
    (asserts! (>= (var-get research-fund-balance) (get total-payout distribution-data)) ERR_INSUFFICIENT_FUNDS)
    
    ;; Update claimed status
    (map-set revenue-distributions distribution-id (merge distribution-data { claimed: true }))
    
    ;; Update contributor earnings
    (map-set contributors (get contributor distribution-data) (merge contributor-data {
      total-earnings: (+ (get total-earnings contributor-data) (get total-payout distribution-data)),
      last-payout-block: block-height
    }))
    
    ;; Update fund balance and track total payouts
    (var-set research-fund-balance (- (var-get research-fund-balance) (get total-payout distribution-data)))
    (var-set total-contributor-payouts (+ (var-get total-contributor-payouts) (get total-payout distribution-data)))
    
    ;; In a real implementation, this would transfer tokens to the contributor
    (ok (get total-payout distribution-data))
  )
)

;; Pharmaceutical licensing management
(define-public (create-pharma-license (licensee principal) (project-id uint) (license-fee uint) (royalty-percentage uint) (discovery-share uint) (duration uint))
  (let (
    (license-id (var-get next-license-id))
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_PROJECT))
  )
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (map-set pharma-licenses license-id {
      licensee: licensee,
      project-id: project-id,
      license-fee: license-fee,
      royalty-percentage: royalty-percentage,
      discovery-share-percentage: discovery-share,
      license-duration: duration,
      execution-timestamp: block-height,
      active: true
    })
    
    ;; Add license fee to project revenue
    (map-set research-projects project-id (merge project-data {
      pharma-license-fees: (+ (get pharma-license-fees project-data) license-fee)
    }))
    
    (var-set next-license-id (+ license-id u1))
    (ok license-id)
  )
)

;; Breakthrough discovery tracking and rewards
(define-public (register-breakthrough-discovery (project-id uint) (discovery-type (string-ascii 100)) (commercial-value uint) (impact-score uint))
  (let (
    (discovery-id (var-get next-discovery-id))
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_PROJECT))
    (contributor-rewards-pool (/ (* commercial-value u30) u100)) ;; 30% of commercial value goes to contributors
  )
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (map-set breakthrough-discoveries discovery-id {
      project-id: project-id,
      discovery-type: discovery-type,
      commercial-value: commercial-value,
      contributor-rewards-pool: contributor-rewards-pool,
      discovery-timestamp: block-height,
      verification-status: true,
      impact-score: impact-score
    })
    
    ;; Update project classification
    (map-set research-projects project-id (merge project-data {
      breakthrough-classification: "breakthrough",
      discovery-bonus-pool: (+ (get discovery-bonus-pool project-data) contributor-rewards-pool)
    }))
    
    (var-set next-discovery-id (+ discovery-id u1))
    (ok discovery-id)
  )
)

;; Read-only functions
(define-read-only (get-contributor-profile (contributor principal))
  (map-get? contributors contributor)
)

(define-read-only (get-data-usage-metrics (contributor principal))
  (map-get? data-usage-metrics contributor)
)

(define-read-only (get-project-financials (project-id uint))
  (map-get? research-projects project-id)
)

(define-read-only (get-distribution-details (distribution-id uint))
  (map-get? revenue-distributions distribution-id)
)

(define-read-only (get-pharma-license (license-id uint))
  (map-get? pharma-licenses license-id)
)

(define-read-only (get-breakthrough-discovery (discovery-id uint))
  (map-get? breakthrough-discoveries discovery-id)
)

(define-read-only (get-platform-metrics)
  {
    total-platform-revenue: (var-get total-platform-revenue),
    total-contributor-payouts: (var-get total-contributor-payouts),
    research-fund-balance: (var-get research-fund-balance),
    next-distribution-id: (var-get next-distribution-id),
    next-discovery-id: (var-get next-discovery-id)
  }
)

(define-read-only (calculate-projected-earnings (contributor principal) (project-id uint))
  (match (map-get? contributors contributor)
    contributor-data
    (match (map-get? data-usage-metrics contributor)
      usage-data
      (match (map-get? research-projects project-id)
        project-data
        (let (
          (base-amount (calculate-base-payout (get data-value-score usage-data) (get revenue-pool project-data)))
          (tier-multiplier (get-tier-multiplier (get participation-tier contributor-data)))
          (bonus-amount (calculate-breakthrough-bonus contributor project-id))
        )
          (some (+ (* base-amount tier-multiplier) bonus-amount))
        )
        none
      )
      none
    )
    none
  )
)

;; Private helper functions
(define-private (calculate-usage-value (usage-type (string-ascii 30)) (quality-score uint))
  (if (is-eq usage-type "premium")
    (* quality-score u5)
    (* quality-score u2)
  )
)

(define-private (get-tier-multiplier (tier (string-ascii 20)))
  (if (is-eq tier "breakthrough")
    TIER_BREAKTHROUGH_MULTIPLIER
    (if (is-eq tier "discovery")
      TIER_DISCOVERY_MULTIPLIER
      (if (is-eq tier "premium")
        TIER_PREMIUM_MULTIPLIER
        TIER_BASIC_MULTIPLIER
      )
    )
  )
)

(define-private (calculate-base-payout (value-score uint) (revenue-pool uint))
  ;; Simplified calculation: distribute based on proportional value contribution
  (/ (* value-score revenue-pool) u10000)
)

(define-private (calculate-breakthrough-bonus (contributor principal) (project-id uint))
  (match (map-get? data-usage-metrics contributor)
    usage-data
    (* (get breakthrough-contributions usage-data) u1000) ;; 1000 per breakthrough contribution
    u0
  )
)

;; Administrative functions
(define-public (set-treasury-manager (new-manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set treasury-manager new-manager)
    (ok true)
  )
)

(define-public (fund-research-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender (var-get treasury-manager)) ERR_NOT_AUTHORIZED)
    (var-set research-fund-balance (+ (var-get research-fund-balance) amount))
    (ok true)
  )
)

(define-public (withdraw-platform-fees (recipient principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= amount (var-get research-fund-balance)) ERR_INSUFFICIENT_FUNDS)
    (var-set research-fund-balance (- (var-get research-fund-balance) amount))
    ;; In a real implementation, this would transfer tokens to the recipient
    (ok amount)
  )
)

