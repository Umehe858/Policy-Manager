;; Simple Insurance Policy Manager
;; Basic coverage with automated claims

(define-constant administrator tx-sender)
(define-constant err-admin-access (err u800))
(define-constant err-not-operational (err u801))
(define-constant err-operational (err u802))
(define-constant err-policy-invalid (err u803))
(define-constant err-premium-insufficient (err u804))
(define-constant err-not-policyholder (err u805))
(define-constant err-claim-invalid (err u806))
(define-constant err-coverage-name-empty (err u807))
(define-constant err-premium-zero (err u808))
(define-constant err-coverage-limit-invalid (err u809))
(define-constant err-identifier-invalid (err u810))
(define-constant err-payout-failed (err u811))
(define-constant err-adjuster-unauthorized (err u812))
(define-constant err-adjuster-self (err u813))
(define-constant err-term-expired (err u814))

(define-data-var operational bool false)
(define-data-var policy-counter uint u0)
(define-data-var claim-counter uint u0)

(define-map insurance-policies
  { policy-id: uint }
  {
    coverage-name: (string-ascii 50),
    reserve-pool: uint,
    premium-amount: uint,
    coverage-limit: uint,
    policyholders: (list 200 principal),
    claims-adjuster: principal,
    policy-term: uint,
    effective-date: uint
  }
)

(define-map insurance-claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    payout-requested: uint,
    claim-status: (string-ascii 20),
    filed-date: uint
  }
)

(define-map audit-entries
  { entry-id: uint }
  {
    action-name: (string-ascii 20),
    policy-id: (optional uint),
    claim-id: (optional uint),
    involved-party: (optional principal),
    monetary-value: (optional uint)
  }
)

(define-data-var entry-counter uint u0)

(define-private (create-audit-entry (action-name (string-ascii 20)) (policy-id (optional uint)) (claim-id (optional uint)) (involved-party (optional principal)) (monetary-value (optional uint)))
  (let ((entry-id (+ (var-get entry-counter) u1)))
    (var-set entry-counter entry-id)
    (map-set audit-entries { entry-id: entry-id } 
      { action-name: action-name, policy-id: policy-id, claim-id: claim-id, involved-party: involved-party, monetary-value: monetary-value })
    entry-id
  )
)

(define-public (make-operational)
  (begin
    (asserts! (is-eq tx-sender administrator) err-admin-access)
    (asserts! (not (var-get operational)) err-operational)
    (var-set operational true)
    (create-audit-entry "operational" none none none none)
    (ok true)
  )
)

(define-public (create-policy (coverage-name (string-ascii 50)) (premium-amount uint) (coverage-limit uint) (claims-adjuster principal) (policy-term uint))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (> (len coverage-name) u0) err-coverage-name-empty)
    (asserts! (> premium-amount u0) err-premium-zero)
    (asserts! (> coverage-limit premium-amount) err-coverage-limit-invalid)
    (asserts! (not (is-eq claims-adjuster tx-sender)) err-adjuster-self)
    (asserts! (> policy-term u0) err-term-expired)
    (let ((policy-id (+ (var-get policy-counter) u1)))
      (map-set insurance-policies { policy-id: policy-id } 
        { coverage-name: coverage-name, reserve-pool: u0, premium-amount: premium-amount, 
          coverage-limit: coverage-limit, policyholders: (list), claims-adjuster: claims-adjuster, 
          policy-term: policy-term, effective-date: block-height })
      (var-set policy-counter policy-id)
      (create-audit-entry "policy-created" (some policy-id) none (some claims-adjuster) none)
      (ok policy-id)
    )
  )
)

(define-public (pay-premium (policy-id uint))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (<= policy-id (var-get policy-counter)) err-policy-invalid)
    (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) err-policy-invalid)))
      (asserts! (is-eq (stx-transfer? (get premium-amount policy) tx-sender (as-contract tx-sender)) (ok true)) err-premium-insufficient)
      (create-audit-entry "premium-paid" (some policy-id) none (some tx-sender) none)
      (ok true)
    )
  )
)

(define-public (enroll-policyholder (policy-id uint) (holder principal))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (<= policy-id (var-get policy-counter)) err-policy-invalid)
    (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) err-policy-invalid)))
      (asserts! (is-eq tx-sender (get claims-adjuster policy)) err-adjuster-unauthorized)
      (asserts! (not (is-eq holder tx-sender)) err-adjuster-self)
      (map-set insurance-policies { policy-id: policy-id } 
        (merge policy { reserve-pool: (+ (get reserve-pool policy) (get premium-amount policy)), 
                       policyholders: (unwrap! (as-max-len? (append (get policyholders policy) holder) u200) err-policy-invalid) }))
      (create-audit-entry "enrolled" (some policy-id) none (some holder) none)
      (ok true)
    )
  )
)

(define-public (file-claim (policy-id uint) (payout-requested uint))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (<= policy-id (var-get policy-counter)) err-policy-invalid)
    (asserts! (> payout-requested u0) err-payout-failed)
    (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) err-policy-invalid)) 
          (claim-id (+ (var-get claim-counter) u1)))
      (asserts! (is-some (index-of (get policyholders policy) tx-sender)) err-not-policyholder)
      (asserts! (<= payout-requested (get coverage-limit policy)) err-premium-insufficient)
      (asserts! (<= block-height (+ (get effective-date policy) (get policy-term policy))) err-term-expired)
      (map-set insurance-claims { claim-id: claim-id } 
        { policy-id: policy-id, claimant: tx-sender, payout-requested: payout-requested, 
          claim-status: "under-review", filed-date: block-height })
      (var-set claim-counter claim-id)
      (create-audit-entry "claim-filed" (some policy-id) (some claim-id) (some tx-sender) (some payout-requested))
      (ok claim-id)
    )
  )
)

(define-public (adjudicate-claim (claim-id uint) (approve bool))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (<= claim-id (var-get claim-counter)) err-claim-invalid)
    (let ((claim (unwrap! (map-get? insurance-claims { claim-id: claim-id }) err-claim-invalid)) 
          (policy (unwrap! (map-get? insurance-policies { policy-id: (get policy-id claim) }) err-policy-invalid)))
      (asserts! (is-eq tx-sender (get claims-adjuster policy)) err-adjuster-unauthorized)
      (asserts! (<= block-height (+ (get filed-date claim) (get policy-term policy))) err-term-expired)
      (if approve
        (begin
          (asserts! (>= (get reserve-pool policy) (get payout-requested claim)) err-premium-insufficient)
          (map-set insurance-policies { policy-id: (get policy-id claim) } 
            (merge policy { reserve-pool: (- (get reserve-pool policy) (get payout-requested claim)) }))
          (unwrap! (as-contract (stx-transfer? (get payout-requested claim) tx-sender (get claimant claim))) err-premium-insufficient)
          (map-set insurance-claims { claim-id: claim-id } (merge claim { claim-status: "paid" }))
          (create-audit-entry "claim-paid" (some (get policy-id claim)) (some claim-id) (some (get claimant claim)) (some (get payout-requested claim)))
        )
        (begin
          (map-set insurance-claims { claim-id: claim-id } (merge claim { claim-status: "denied" }))
          (create-audit-entry "claim-denied" (some (get policy-id claim)) (some claim-id) (some (get claimant claim)) none)
        )
      )
      (ok true)
    )
  )
)

(define-public (transfer-adjuster-role (policy-id uint) (new-adjuster principal))
  (begin
    (asserts! (var-get operational) err-not-operational)
    (asserts! (<= policy-id (var-get policy-counter)) err-policy-invalid)
    (asserts! (not (is-eq new-adjuster tx-sender)) err-adjuster-self)
    (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) err-policy-invalid)))
      (asserts! (is-eq tx-sender (get claims-adjuster policy)) err-adjuster-unauthorized)
      (map-set insurance-policies { policy-id: policy-id } (merge policy { claims-adjuster: new-adjuster }))
      (create-audit-entry "adjuster-changed" (some policy-id) none (some new-adjuster) none)
      (ok true)
    )
  )
)

(define-read-only (retrieve-policy (policy-id uint))
  (ok (unwrap! (map-get? insurance-policies { policy-id: policy-id }) err-policy-invalid))
)

(define-read-only (retrieve-claim (claim-id uint))
  (ok (unwrap! (map-get? insurance-claims { claim-id: claim-id }) err-claim-invalid))
)

(define-read-only (retrieve-audit (entry-id uint))
  (ok (unwrap! (map-get? audit-entries { entry-id: entry-id }) err-identifier-invalid))
)

(define-read-only (total-audits)
  (ok (var-get entry-counter))
)