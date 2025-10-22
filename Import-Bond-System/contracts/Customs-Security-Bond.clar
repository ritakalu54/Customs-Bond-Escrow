;; Customs Bond Escrow Contract
;; Decentralized escrow system for international trade customs bonds with automated compliance-based release mechanisms
;; Enables importers to post bonds that are automatically released upon customs compliance verification or forfeited upon failure

;; Error codes for validation and authorization failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-BOND-NOT-FOUND (err u101))
(define-constant ERR-BOND-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-BOND-AMOUNT (err u103))
(define-constant ERR-BOND-NOT-ACTIVE (err u104))
(define-constant ERR-BOND-ALREADY-RELEASED (err u105))
(define-constant ERR-BOND-ALREADY-FORFEITED (err u106))
(define-constant ERR-INVALID-COMPLIANCE-STATUS (err u107))
(define-constant ERR-COMPLIANCE-PERIOD-EXPIRED (err u108))
(define-constant ERR-INVALID-BOND-AMOUNT (err u109))
(define-constant ERR-TRANSFER-FAILED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))
(define-constant ERR-ZERO-AMOUNT (err u112))

;; Administrative principal with contract management privileges
(define-constant contract-administrator tx-sender)

;; Bond lifecycle state identifiers
(define-constant bond-status-active u1)
(define-constant bond-status-released u2)
(define-constant bond-status-forfeited u3)

;; Compliance verification state identifiers
(define-constant compliance-pending u0)
(define-constant compliance-verified u1)
(define-constant compliance-failed u2)

;; Financial constraints for bond amounts in microSTX
(define-constant minimum-bond-amount u1000000)
(define-constant maximum-bond-amount u1000000000000)

;; Temporal constraint for compliance verification period in blocks
(define-constant maximum-compliance-blocks u52560)

;; Primary data structure storing all bond escrow records
(define-map bond-records
  { bond-identifier: uint }
  {
    importer-address: principal,
    escrowed-amount: uint,
    current-status: uint,
    creation-block: uint,
    compliance-deadline-block: uint,
    verification-state: uint,
    declaration-document-hash: (buff 32),
    release-requirement-description: (string-utf8 500)
  }
)

;; Registry of customs officials authorized to verify compliance
(define-map customs-official-registry
  { official-address: principal }
  { is-authorized: bool, authorization-block: uint }
)

;; Detailed records of compliance verification events
(define-map verification-records
  { bond-identifier: uint }
  {
    verifying-official: principal,
    verification-block: uint,
    verification-notes: (string-utf8 500),
    supporting-documents-hash: (buff 32)
  }
)

;; Sequential counter for generating unique bond identifiers
(define-data-var bond-identifier-counter uint u1)

;; Aggregate count of bonds in active status
(define-data-var active-bond-count uint u0)

;; Validates that a principal address is not the burn address
(define-private (validate-principal-address (address principal))
  (not (is-eq address 'SP000000000000000000002Q6VF78))
)

;; Ensures bond amount falls within acceptable range limits
(define-private (validate-bond-amount (amount uint))
  (and (>= amount minimum-bond-amount) (<= amount maximum-bond-amount))
)

;; Verifies compliance deadline is in future and within maximum allowed period
(define-private (validate-compliance-deadline (deadline-block uint))
  (and (> deadline-block block-height) 
       (<= (- deadline-block block-height) maximum-compliance-blocks))
)

;; Confirms compliance status is a valid verification result
(define-private (validate-compliance-result (result-status uint))
  (or (is-eq result-status compliance-verified) (is-eq result-status compliance-failed))
)

;; Checks that a hash buffer contains non-zero data
(define-private (validate-hash-buffer (hash-value (buff 32)))
  (not (is-eq hash-value 0x0000000000000000000000000000000000000000000000000000000000000000))
)

;; Ensures string input has non-zero length
(define-private (validate-string-content (text-input (string-utf8 500)))
  (> (len text-input) u0)
)

;; Retrieves bond record or returns error if not found
(define-private (fetch-bond-record (bond-identifier uint))
  (ok (unwrap! (map-get? bond-records { bond-identifier: bond-identifier }) ERR-BOND-NOT-FOUND))
)

;; Checks authorization status of a customs official
(define-read-only (check-official-authorization (official-address principal))
  (default-to false (get is-authorized (map-get? customs-official-registry { official-address: official-address })))
)

;; Grants verification authority to a customs official
(define-public (grant-official-authorization (official-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-principal-address official-address) ERR-INVALID-INPUT)
    (map-set customs-official-registry 
      { official-address: official-address }
      { is-authorized: true, authorization-block: block-height }
    )
    (ok true)
  )
)

;; Revokes verification authority from a customs official
(define-public (revoke-official-authorization (official-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-principal-address official-address) ERR-INVALID-INPUT)
    (asserts! (check-official-authorization official-address) ERR-UNAUTHORIZED-ACCESS)
    (map-delete customs-official-registry { official-address: official-address })
    (ok true)
  )
)

;; Establishes a new customs bond escrow with specified parameters
(define-public (establish-bond-escrow 
  (bond-amount uint)
  (compliance-deadline-block uint)
  (declaration-hash (buff 32))
  (release-conditions (string-utf8 500))
)
  (let
    (
      (new-bond-identifier (var-get bond-identifier-counter))
    )
    (asserts! (validate-bond-amount bond-amount) ERR-INVALID-BOND-AMOUNT)
    (asserts! (validate-compliance-deadline compliance-deadline-block) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (asserts! (validate-hash-buffer declaration-hash) ERR-INVALID-INPUT)
    (asserts! (validate-string-content release-conditions) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? bond-records { bond-identifier: new-bond-identifier })) ERR-BOND-ALREADY-EXISTS)
    (try! (stx-transfer? bond-amount tx-sender (as-contract tx-sender)))
    (map-set bond-records
      { bond-identifier: new-bond-identifier }
      {
        importer-address: tx-sender,
        escrowed-amount: bond-amount,
        current-status: bond-status-active,
        creation-block: block-height,
        compliance-deadline-block: compliance-deadline-block,
        verification-state: compliance-pending,
        declaration-document-hash: declaration-hash,
        release-requirement-description: release-conditions
      }
    )
    (var-set bond-identifier-counter (+ new-bond-identifier u1))
    (var-set active-bond-count (+ (var-get active-bond-count) u1))
    (ok new-bond-identifier)
  )
)

;; Processes compliance verification and triggers appropriate bond resolution
(define-public (record-compliance-verification 
  (bond-identifier uint)
  (verification-result uint)
  (inspector-notes (string-utf8 500))
  (evidence-hash (buff 32))
)
  (let
    (
      (bond-data (unwrap! (fetch-bond-record bond-identifier) ERR-BOND-NOT-FOUND))
    )
    (asserts! (> bond-identifier u0) ERR-INVALID-INPUT)
    (asserts! (validate-compliance-result verification-result) ERR-INVALID-COMPLIANCE-STATUS)
    (asserts! (validate-string-content inspector-notes) ERR-INVALID-INPUT)
    (asserts! (validate-hash-buffer evidence-hash) ERR-INVALID-INPUT)
    (asserts! (check-official-authorization tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-status bond-data) bond-status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (<= block-height (get compliance-deadline-block bond-data)) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (map-set bond-records
      { bond-identifier: bond-identifier }
      (merge bond-data { verification-state: verification-result })
    )
    (map-set verification-records
      { bond-identifier: bond-identifier }
      {
        verifying-official: tx-sender,
        verification-block: block-height,
        verification-notes: inspector-notes,
        supporting-documents-hash: evidence-hash
      }
    )
    (if (is-eq verification-result compliance-verified)
      (try! (execute-bond-release bond-identifier))
      (try! (execute-bond-forfeiture bond-identifier))
    )
    (ok true)
  )
)

;; Returns escrowed funds to importer after successful compliance verification
(define-private (execute-bond-release (bond-identifier uint))
  (let
    (
      (bond-data (unwrap! (fetch-bond-record bond-identifier) ERR-BOND-NOT-FOUND))
    )
    (asserts! (is-eq (get current-status bond-data) bond-status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (is-eq (get verification-state bond-data) compliance-verified) ERR-INVALID-COMPLIANCE-STATUS)
    (map-set bond-records
      { bond-identifier: bond-identifier }
      (merge bond-data { current-status: bond-status-released })
    )
    (try! (as-contract (stx-transfer? (get escrowed-amount bond-data) tx-sender (get importer-address bond-data))))
    (var-set active-bond-count (- (var-get active-bond-count) u1))
    (ok true)
  )
)

;; Retains escrowed funds after failed compliance verification
(define-private (execute-bond-forfeiture (bond-identifier uint))
  (let
    (
      (bond-data (unwrap! (fetch-bond-record bond-identifier) ERR-BOND-NOT-FOUND))
    )
    (asserts! (is-eq (get current-status bond-data) bond-status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (is-eq (get verification-state bond-data) compliance-failed) ERR-INVALID-COMPLIANCE-STATUS)
    (map-set bond-records
      { bond-identifier: bond-identifier }
      (merge bond-data { current-status: bond-status-forfeited })
    )
    (var-set active-bond-count (- (var-get active-bond-count) u1))
    (ok true)
  )
)

;; Handles automatic forfeiture of bonds that exceed compliance deadline
(define-public (handle-expired-bond (bond-identifier uint))
  (let
    (
      (bond-data (unwrap! (fetch-bond-record bond-identifier) ERR-BOND-NOT-FOUND))
    )
    (asserts! (> bond-identifier u0) ERR-INVALID-INPUT)
    (asserts! 
      (or (is-eq tx-sender contract-administrator)
          (check-official-authorization tx-sender))
      ERR-UNAUTHORIZED-ACCESS
    )
    (asserts! (is-eq (get current-status bond-data) bond-status-active) ERR-BOND-NOT-ACTIVE)
    (asserts! (> block-height (get compliance-deadline-block bond-data)) ERR-COMPLIANCE-PERIOD-EXPIRED)
    (map-set bond-records
      { bond-identifier: bond-identifier }
      (merge bond-data { 
        verification-state: compliance-failed,
        current-status: bond-status-forfeited 
      })
    )
    (var-set active-bond-count (- (var-get active-bond-count) u1))
    (ok true)
  )
)

;; Allows administrator to withdraw accumulated forfeited funds
(define-public (transfer-forfeited-funds (withdrawal-amount uint))
  (let
    (
      (available-balance (stx-get-balance (as-contract tx-sender)))
    )
    (asserts! (> withdrawal-amount u0) ERR-ZERO-AMOUNT)
    (asserts! (<= withdrawal-amount available-balance) ERR-INSUFFICIENT-BOND-AMOUNT)
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender contract-administrator)))
    (ok true)
  )
)

;; Retrieves complete bond record information
(define-read-only (query-bond-details (bond-identifier uint))
  (begin
    (asserts! (> bond-identifier u0) ERR-INVALID-INPUT)
    (ok (map-get? bond-records { bond-identifier: bond-identifier }))
  )
)

;; Retrieves compliance verification record details
(define-read-only (query-verification-details (bond-identifier uint))
  (begin
    (asserts! (> bond-identifier u0) ERR-INVALID-INPUT)
    (ok (map-get? verification-records { bond-identifier: bond-identifier }))
  )
)

;; Returns current count of active bonds in the system
(define-read-only (query-active-bond-count)
  (var-get active-bond-count)
)

;; Returns the next bond identifier that will be assigned
(define-read-only (query-next-bond-identifier)
  (var-get bond-identifier-counter)
)

;; Returns total balance of forfeited funds held by contract
(define-read-only (query-forfeited-funds-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; Determines whether a bond has exceeded its compliance deadline
(define-read-only (check-bond-expiration (bond-identifier uint))
  (begin
    (asserts! (> bond-identifier u0) ERR-INVALID-INPUT)
    (ok 
      (match (map-get? bond-records { bond-identifier: bond-identifier })
        bond-data 
        (and 
          (is-eq (get current-status bond-data) bond-status-active)
          (> block-height (get compliance-deadline-block bond-data))
        )
        false
      )
    )
  )
)