;; Rental Deposit Protection Smart Contract
;; Securely holds rental security deposits in escrow until lease agreements conclude

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-DEPOSIT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-ALREADY-FUNDED (err u103))
(define-constant ERR-NOT-FUNDED (err u104))
(define-constant ERR-LEASE-NOT-ENDED (err u105))
(define-constant ERR-ALREADY-RELEASED (err u106))
(define-constant ERR-CLAIM-EXCEEDS-DEPOSIT (err u107))
(define-constant ERR-INVALID-DATES (err u108))
(define-constant ERR-ALREADY-DISPUTED (err u109))
(define-constant ERR-NOT-IN-DISPUTE (err u110))
(define-constant ERR-CLAIM-DEADLINE-PASSED (err u111))
(define-constant ERR-CANNOT-CANCEL (err u112))
(define-constant ERR-INVALID-RESOLUTION (err u113))
(define-constant ERR-NO-ACTIVE-CLAIM (err u114))
(define-constant ERR-TRANSFER-FAILED (err u115))
(define-constant ERR-INVALID-STATUS (err u116))

;; Claim deadline in blocks after lease end (approximately 30 days)
(define-constant CLAIM-DEADLINE-BLOCKS u4320)

;; Deposit status codes
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-CLAIMED u2)
(define-constant STATUS-DISPUTED u3)
(define-constant STATUS-RELEASED u4)
(define-constant STATUS-CANCELLED u5)

;; Data Variables
(define-data-var deposit-nonce uint u0)
(define-data-var arbitrator principal CONTRACT-OWNER)

;; Data Maps
(define-map deposits
  uint
  {
    landlord: principal,
    tenant: principal,
    amount: uint,
    funded-amount: uint,
    property-id: (string-ascii 64),
    lease-start: uint,
    lease-end: uint,
    created-at: uint,
    status: uint,
    claim-amount: uint,
    claim-reason: (string-utf8 256),
    dispute-reason: (string-utf8 256),
    landlord-released: uint,
    tenant-released: uint
  }
)

(define-map landlord-deposit-list
  principal
  (list 100 uint)
)

(define-map tenant-deposit-map
  principal
  uint
)

;; Private Functions

(define-private (get-next-deposit-id)
  (let
    (
      (current-nonce (var-get deposit-nonce))
    )
    (var-set deposit-nonce (+ current-nonce u1))
    current-nonce
  )
)

(define-private (add-to-landlord-list (landlord principal) (deposit-id uint))
  (let
    (
      (current-list (default-to (list) (map-get? landlord-deposit-list landlord)))
    )
    (map-set landlord-deposit-list landlord (unwrap-panic (as-max-len? (append current-list deposit-id) u100)))
  )
)

(define-private (transfer-stx (amount uint) (recipient principal))
  (if (> amount u0)
    (as-contract (stx-transfer? amount tx-sender recipient))
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-deposit-info (deposit-id uint))
  (map-get? deposits deposit-id)
)

(define-read-only (get-deposit-status (deposit-id uint))
  (match (map-get? deposits deposit-id)
    deposit (ok (get status deposit))
    ERR-DEPOSIT-NOT-FOUND
  )
)

(define-read-only (get-landlord-deposits (landlord principal))
  (default-to (list) (map-get? landlord-deposit-list landlord))
)

(define-read-only (get-tenant-deposit (tenant principal))
  (map-get? tenant-deposit-map tenant)
)

(define-read-only (get-arbitrator)
  (ok (var-get arbitrator))
)

(define-read-only (is-claim-deadline-passed (deposit-id uint))
  (match (map-get? deposits deposit-id)
    deposit
      (ok (> stacks-block-height (+ (get lease-end deposit) CLAIM-DEADLINE-BLOCKS)))
    ERR-DEPOSIT-NOT-FOUND
  )
)

(define-read-only (calculate-remaining-balance (deposit-id uint))
  (match (map-get? deposits deposit-id)
    deposit
      (ok (- (get funded-amount deposit) (+ (get landlord-released deposit) (get tenant-released deposit))))
    ERR-DEPOSIT-NOT-FOUND
  )
)

(define-read-only (get-contract-balance)
  (ok (stx-get-balance (as-contract tx-sender)))
)

;; Public Functions

(define-public (set-arbitrator (new-arbitrator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set arbitrator new-arbitrator)
    (ok true)
  )
)

(define-public (create-deposit-agreement 
  (tenant principal)
  (amount uint)
  (property-id (string-ascii 64))
  (lease-start uint)
  (lease-end uint)
)
  (let
    (
      (deposit-id (get-next-deposit-id))
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (< lease-start lease-end) ERR-INVALID-DATES)
    (asserts! (not (is-eq tx-sender tenant)) ERR-NOT-AUTHORIZED)
    
    (map-set deposits deposit-id
      {
        landlord: tx-sender,
        tenant: tenant,
        amount: amount,
        funded-amount: u0,
        property-id: property-id,
        lease-start: lease-start,
        lease-end: lease-end,
        created-at: stacks-block-height,
        status: STATUS-PENDING,
        claim-amount: u0,
        claim-reason: u"",
        dispute-reason: u"",
        landlord-released: u0,
        tenant-released: u0
      }
    )
    
    (add-to-landlord-list tx-sender deposit-id)
    (map-set tenant-deposit-map tenant deposit-id)
    
    (ok deposit-id)
  )
)

(define-public (fund-deposit (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get tenant deposit)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-PENDING) ERR-ALREADY-FUNDED)
    (asserts! (is-eq (get funded-amount deposit) u0) ERR-ALREADY-FUNDED)
    
    (try! (stx-transfer? (get amount deposit) tx-sender (as-contract tx-sender)))
    
    (map-set deposits deposit-id
      (merge deposit {
        funded-amount: (get amount deposit),
        status: STATUS-ACTIVE
      })
    )
    
    (ok true)
  )
)

(define-public (release-full-deposit (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get landlord deposit)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (asserts! (>= stacks-block-height (get lease-end deposit)) ERR-LEASE-NOT-ENDED)
    
    (try! (transfer-stx (get funded-amount deposit) (get tenant deposit)))
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-RELEASED,
        tenant-released: (get funded-amount deposit)
      })
    )
    
    (ok true)
  )
)

(define-public (claim-deposit (deposit-id uint) (claim-amount uint) (reason (string-utf8 256)))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get landlord deposit)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (asserts! (>= stacks-block-height (get lease-end deposit)) ERR-LEASE-NOT-ENDED)
    (asserts! (<= claim-amount (get funded-amount deposit)) ERR-CLAIM-EXCEEDS-DEPOSIT)
    (asserts! (> claim-amount u0) ERR-INVALID-AMOUNT)
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-CLAIMED,
        claim-amount: claim-amount,
        claim-reason: reason
      })
    )
    
    (ok true)
  )
)

(define-public (accept-claim (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
      (claim-amount (get claim-amount deposit))
      (remaining-amount (- (get funded-amount deposit) claim-amount))
    )
    (asserts! (is-eq tx-sender (get tenant deposit)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-CLAIMED) ERR-NO-ACTIVE-CLAIM)
    
    (try! (transfer-stx claim-amount (get landlord deposit)))
    (try! (transfer-stx remaining-amount (get tenant deposit)))
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-RELEASED,
        landlord-released: claim-amount,
        tenant-released: remaining-amount
      })
    )
    
    (ok true)
  )
)

(define-public (dispute-claim (deposit-id uint) (dispute-reason (string-utf8 256)))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get tenant deposit)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-CLAIMED) ERR-NO-ACTIVE-CLAIM)
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-DISPUTED,
        dispute-reason: dispute-reason
      })
    )
    
    (ok true)
  )
)

(define-public (resolve-dispute (deposit-id uint) (landlord-amount uint) (tenant-amount uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
      (total-allocation (+ landlord-amount tenant-amount))
    )
    (asserts! (is-eq tx-sender (var-get arbitrator)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-DISPUTED) ERR-NOT-IN-DISPUTE)
    (asserts! (is-eq total-allocation (get funded-amount deposit)) ERR-INVALID-RESOLUTION)
    
    (try! (transfer-stx landlord-amount (get landlord deposit)))
    (try! (transfer-stx tenant-amount (get tenant deposit)))
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-RELEASED,
        landlord-released: landlord-amount,
        tenant-released: tenant-amount
      })
    )
    
    (ok true)
  )
)

(define-public (auto-release-deposit (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
      (deadline-passed (> stacks-block-height (+ (get lease-end deposit) CLAIM-DEADLINE-BLOCKS)))
    )
    (asserts! (is-eq (get status deposit) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (asserts! deadline-passed ERR-CLAIM-DEADLINE-PASSED)
    
    (try! (transfer-stx (get funded-amount deposit) (get tenant deposit)))
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-RELEASED,
        tenant-released: (get funded-amount deposit)
      })
    )
    
    (ok true)
  )
)

(define-public (cancel-agreement (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! 
      (or 
        (is-eq tx-sender (get landlord deposit))
        (is-eq tx-sender (get tenant deposit))
      )
      ERR-NOT-AUTHORIZED
    )
    (asserts! (is-eq (get status deposit) STATUS-PENDING) ERR-CANNOT-CANCEL)
    (asserts! (is-eq (get funded-amount deposit) u0) ERR-CANNOT-CANCEL)
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-CANCELLED
      })
    )
    
    (ok true)
  )
)

(define-public (emergency-withdraw (deposit-id uint))
  (let
    (
      (deposit (unwrap! (map-get? deposits deposit-id) ERR-DEPOSIT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status deposit) STATUS-DISPUTED) ERR-NOT-IN-DISPUTE)
    
    (try! (transfer-stx (/ (get funded-amount deposit) u2) (get landlord deposit)))
    (try! (transfer-stx (/ (get funded-amount deposit) u2) (get tenant deposit)))
    
    (map-set deposits deposit-id
      (merge deposit {
        status: STATUS-RELEASED,
        landlord-released: (/ (get funded-amount deposit) u2),
        tenant-released: (/ (get funded-amount deposit) u2)
      })
    )
    
    (ok true)
  )
)

