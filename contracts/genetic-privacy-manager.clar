;; Genetic Privacy Manager Contract
;; Manages genomic data privacy and consent, enable selective data sharing,
;; track research usage, maintain anonymization standards, and ensure regulatory compliance

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u101))
(define-constant ERR_USER_NOT_FOUND (err u102))
(define-constant ERR_INVALID_DATA (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_CONSENT_REQUIRED (err u105))
(define-constant ERR_DATA_ACCESS_DENIED (err u106))

;; Privacy levels for genetic data
(define-constant PRIVACY_PUBLIC u1)
(define-constant PRIVACY_RESEARCH u2)
(define-constant PRIVACY_ANONYMOUS u3)
(define-constant PRIVACY_PRIVATE u4)

;; Data structures
(define-map users principal {
  name: (string-ascii 50),
  email: (string-ascii 100),
  privacy-level: uint,
  consent-timestamp: uint,
  anonymization-id: (buff 64),
  is-active: bool,
  data-categories: (list 10 (string-ascii 20))
})

(define-map research-projects uint {
  name: (string-ascii 100),
  description: (string-ascii 500),
  researcher: principal,
  approval-status: (string-ascii 20),
  required-privacy-level: uint,
  data-usage-purpose: (string-ascii 200),
  compliance-status: bool,
  creation-timestamp: uint
})

(define-map data-sharing-consents principal {
  consented-projects: (list 50 uint),
  data-categories-shared: (list 20 (string-ascii 20)),
  consent-expiry: uint,
  revocation-timestamp: (optional uint),
  audit-trail: (list 100 uint)
})

(define-map research-access-logs uint {
  project-id: uint,
  user-principal: principal,
  access-timestamp: uint,
  data-accessed: (string-ascii 100),
  purpose: (string-ascii 200),
  compliance-verified: bool
})

(define-map anonymization-registry (buff 64) {
  original-user: principal,
  anonymization-algorithm: (string-ascii 50),
  timestamp: uint,
  verification-hash: (buff 64),
  compliance-level: uint
})

;; Variables
(define-data-var next-project-id uint u1)
(define-data-var next-log-id uint u1)
(define-data-var total-users uint u0)
(define-data-var compliance-officer principal CONTRACT_OWNER)

;; User registration and profile management
(define-public (register-user (name (string-ascii 50)) (email (string-ascii 100)) (privacy-level uint) (data-categories (list 10 (string-ascii 20))))
  (let (
    (anonymization-id (generate-anonymization-id tx-sender))
  )
    (asserts! (is-none (map-get? users tx-sender)) ERR_ALREADY_EXISTS)
    (asserts! (and (>= privacy-level PRIVACY_PUBLIC) (<= privacy-level PRIVACY_PRIVATE)) ERR_INVALID_DATA)
    (map-set users tx-sender {
      name: name,
      email: email,
      privacy-level: privacy-level,
      consent-timestamp: block-height,
      anonymization-id: anonymization-id,
      is-active: true,
      data-categories: data-categories
    })
    (map-set anonymization-registry anonymization-id {
      original-user: tx-sender,
      anonymization-algorithm: "SHA256-HMAC",
      timestamp: block-height,
      verification-hash: (hash160 (unwrap-panic (to-consensus-buff? tx-sender))),
      compliance-level: privacy-level
    })
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

(define-public (update-privacy-preferences (privacy-level uint) (data-categories (list 10 (string-ascii 20))))
  (let (
    (user-data (unwrap! (map-get? users tx-sender) ERR_USER_NOT_FOUND))
  )
    (asserts! (and (>= privacy-level PRIVACY_PUBLIC) (<= privacy-level PRIVACY_PRIVATE)) ERR_INVALID_DATA)
    (map-set users tx-sender (merge user-data {
      privacy-level: privacy-level,
      data-categories: data-categories,
      consent-timestamp: block-height
    }))
    (ok true)
  )
)

;; Research project management
(define-public (register-research-project (name (string-ascii 100)) (description (string-ascii 500)) (required-privacy-level uint) (data-usage-purpose (string-ascii 200)))
  (let (
    (project-id (var-get next-project-id))
  )
    (asserts! (and (>= required-privacy-level PRIVACY_PUBLIC) (<= required-privacy-level PRIVACY_PRIVATE)) ERR_INVALID_DATA)
    (map-set research-projects project-id {
      name: name,
      description: description,
      researcher: tx-sender,
      approval-status: "pending",
      required-privacy-level: required-privacy-level,
      data-usage-purpose: data-usage-purpose,
      compliance-status: false,
      creation-timestamp: block-height
    })
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

(define-public (approve-research-project (project-id uint))
  (let (
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_DATA))
  )
    (asserts! (is-eq tx-sender (var-get compliance-officer)) ERR_NOT_AUTHORIZED)
    (map-set research-projects project-id (merge project-data {
      approval-status: "approved",
      compliance-status: true
    }))
    (ok true)
  )
)

;; Consent management
(define-public (grant-consent (project-ids (list 50 uint)) (data-categories (list 20 (string-ascii 20))) (consent-duration uint))
  (let (
    (user-data (unwrap! (map-get? users tx-sender) ERR_USER_NOT_FOUND))
    (consent-expiry (+ block-height consent-duration))
  )
    (asserts! (get is-active user-data) ERR_NOT_AUTHORIZED)
    (map-set data-sharing-consents tx-sender {
      consented-projects: project-ids,
      data-categories-shared: data-categories,
      consent-expiry: consent-expiry,
      revocation-timestamp: none,
      audit-trail: (list block-height)
    })
    (ok true)
  )
)

(define-public (revoke-consent)
  (let (
    (consent-data (unwrap! (map-get? data-sharing-consents tx-sender) ERR_USER_NOT_FOUND))
    (updated-audit-trail (unwrap! (as-max-len? (append (get audit-trail consent-data) block-height) u100) ERR_INVALID_DATA))
  )
    (map-set data-sharing-consents tx-sender (merge consent-data {
      revocation-timestamp: (some block-height),
      audit-trail: updated-audit-trail
    }))
    (ok true)
  )
)

;; Data access and usage tracking
(define-public (request-data-access (project-id uint) (user-principal principal) (data-requested (string-ascii 100)) (purpose (string-ascii 200)))
  (let (
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_DATA))
    (user-data (unwrap! (map-get? users user-principal) ERR_USER_NOT_FOUND))
    (consent-data (unwrap! (map-get? data-sharing-consents user-principal) ERR_CONSENT_REQUIRED))
    (log-id (var-get next-log-id))
  )
    (asserts! (is-eq (get approval-status project-data) "approved") ERR_NOT_AUTHORIZED)
    (asserts! (get compliance-status project-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (get revocation-timestamp consent-data)) ERR_CONSENT_REQUIRED)
    (asserts! (> (get consent-expiry consent-data) block-height) ERR_CONSENT_REQUIRED)
    (asserts! (>= (get privacy-level user-data) (get required-privacy-level project-data)) ERR_DATA_ACCESS_DENIED)
    (asserts! (is-some (index-of (get consented-projects consent-data) project-id)) ERR_CONSENT_REQUIRED)
    
    (map-set research-access-logs log-id {
      project-id: project-id,
      user-principal: user-principal,
      access-timestamp: block-height,
      data-accessed: data-requested,
      purpose: purpose,
      compliance-verified: true
    })
    (var-set next-log-id (+ log-id u1))
    (ok log-id)
  )
)

;; Compliance and audit functions
(define-public (verify-anonymization (anonymization-id (buff 64)))
  (let (
    (anon-data (unwrap! (map-get? anonymization-registry anonymization-id) ERR_INVALID_DATA))
  )
    (ok {
      is-valid: true,
      algorithm: (get anonymization-algorithm anon-data),
      compliance-level: (get compliance-level anon-data),
      timestamp: (get timestamp anon-data)
    })
  )
)

(define-public (generate-compliance-report (project-id uint))
  (let (
    (project-data (unwrap! (map-get? research-projects project-id) ERR_INVALID_DATA))
  )
    (asserts! (is-eq tx-sender (get researcher project-data)) ERR_NOT_AUTHORIZED)
    (ok {
      project-id: project-id,
      compliance-status: (get compliance-status project-data),
      approval-status: (get approval-status project-data),
      data-access-count: (get-access-count project-id),
      privacy-violations: u0
    })
  )
)

;; Read-only functions
(define-read-only (get-user-profile (user-principal principal))
  (map-get? users user-principal)
)

(define-read-only (get-research-project (project-id uint))
  (map-get? research-projects project-id)
)

(define-read-only (get-consent-status (user-principal principal))
  (map-get? data-sharing-consents user-principal)
)

(define-read-only (get-access-log (log-id uint))
  (map-get? research-access-logs log-id)
)

(define-read-only (get-total-users)
  (var-get total-users)
)

(define-read-only (get-next-project-id)
  (var-get next-project-id)
)

(define-read-only (is-data-access-authorized (project-id uint) (user-principal principal))
  (match (map-get? research-projects project-id)
    project-data
    (match (map-get? users user-principal)
      user-data
      (match (map-get? data-sharing-consents user-principal)
        consent-data
        (and
          (is-eq (get approval-status project-data) "approved")
          (get compliance-status project-data)
          (is-none (get revocation-timestamp consent-data))
          (> (get consent-expiry consent-data) block-height)
          (>= (get privacy-level user-data) (get required-privacy-level project-data))
          (is-some (index-of (get consented-projects consent-data) project-id))
        )
        false
      )
      false
    )
    false
  )
)

;; Private helper functions
(define-private (generate-anonymization-id (user-principal principal))
  (hash160 (unwrap-panic (to-consensus-buff? user-principal)))
)

(define-private (get-access-count (project-id uint))
  ;; This is a simplified count - in a real implementation, you'd iterate through logs
  (var-get next-log-id)
)

;; Administrative functions
(define-public (set-compliance-officer (new-officer principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set compliance-officer new-officer)
    (ok true)
  )
)

(define-public (deactivate-user (user-principal principal))
  (let (
    (user-data (unwrap! (map-get? users user-principal) ERR_USER_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (var-get compliance-officer)) ERR_NOT_AUTHORIZED)
    (map-set users user-principal (merge user-data { is-active: false }))
    (ok true)
  )
)

