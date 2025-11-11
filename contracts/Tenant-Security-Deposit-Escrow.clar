(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-UNAUTHORIZED (err u101))
(define-constant ERR-LEASE-NOT-FOUND (err u102))
(define-constant ERR-LEASE-EXISTS (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-ALREADY-PAID (err u105))
(define-constant ERR-NOT-PAID (err u106))
(define-constant ERR-DISPUTE-EXISTS (err u107))
(define-constant ERR-LEASE-ACTIVE (err u108))
(define-constant ERR-LEASE-EXPIRED (err u109))
(define-constant ERR-INSUFFICIENT-FUNDS (err u110))
(define-constant ERR-ALREADY-RELEASED (err u111))
(define-constant ERR-TOO-EARLY (err u112))
(define-constant ERR-EXTENSION-EXISTS (err u113))
(define-constant ERR-NO-EXTENSION-PENDING (err u114))
(define-constant ERR-ALREADY-APPROVED (err u115))

(define-data-var next-lease-id uint u1)
(define-data-var platform-fee-rate uint u250)
(define-data-var dispute-window uint u1440)
(define-data-var min-deposit uint u1000000)

(define-map leases
    { lease-id: uint }
    {
        landlord: principal,
        tenant: principal,
        deposit-amount: uint,
        monthly-rent: uint,
        lease-start: uint,
        lease-end: uint,
        deposit-paid: bool,
        lease-active: bool,
        deposit-released: bool,
        property-address: (string-ascii 200),
    }
)

(define-map deposits
    { lease-id: uint }
    {
        amount: uint,
        paid-at: uint,
        released-to: (optional principal),
        released-at: (optional uint),
        dispute-active: bool,
    }
)

(define-map disputes
    { lease-id: uint }
    {
        initiated-by: principal,
        initiated-at: uint,
        reason: (string-ascii 500),
        resolved: bool,
        winner: (optional principal),
        resolved-at: (optional uint),
    }
)

(define-map damage-reports
    { lease-id: uint }
    {
        reporter: principal,
        amount-claimed: uint,
        description: (string-ascii 500),
        reported-at: uint,
        approved: bool,
        processed: bool,
    }
)

(define-map lease-extensions
    { lease-id: uint }
    {
        requested-by: principal,
        extension-blocks: uint,
        new-monthly-rent: uint,
        requested-at: uint,
        landlord-approved: bool,
        tenant-approved: bool,
        executed: bool,
    }
)

(define-read-only (get-lease (lease-id uint))
    (map-get? leases { lease-id: lease-id })
)

(define-read-only (get-deposit (lease-id uint))
    (map-get? deposits { lease-id: lease-id })
)

(define-read-only (get-dispute (lease-id uint))
    (map-get? disputes { lease-id: lease-id })
)

(define-read-only (get-damage-report (lease-id uint))
    (map-get? damage-reports { lease-id: lease-id })
)

(define-read-only (get-lease-extension (lease-id uint))
    (map-get? lease-extensions { lease-id: lease-id })
)

(define-read-only (get-contract-balance)
    (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-next-lease-id)
    (var-get next-lease-id)
)

(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-rate)
)

(define-read-only (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-public (create-lease
        (tenant principal)
        (deposit-amount uint)
        (monthly-rent uint)
        (lease-duration uint)
        (property-address (string-ascii 200))
    )
    (let (
            (lease-id (var-get next-lease-id))
            (current-block stacks-block-height)
            (lease-end (+ current-block lease-duration))
        )
        (asserts! (>= deposit-amount (var-get min-deposit)) ERR-INVALID-AMOUNT)
        (asserts! (> monthly-rent u0) ERR-INVALID-AMOUNT)
        (asserts! (> lease-duration u0) ERR-INVALID-AMOUNT)
        (asserts! (not (is-eq tx-sender tenant)) ERR-UNAUTHORIZED)
        (asserts! (is-none (map-get? leases { lease-id: lease-id }))
            ERR-LEASE-EXISTS
        )

        (map-set leases { lease-id: lease-id } {
            landlord: tx-sender,
            tenant: tenant,
            deposit-amount: deposit-amount,
            monthly-rent: monthly-rent,
            lease-start: current-block,
            lease-end: lease-end,
            deposit-paid: false,
            lease-active: false,
            deposit-released: false,
            property-address: property-address,
        })

        (var-set next-lease-id (+ lease-id u1))
        (ok lease-id)
    )
)

(define-public (pay-deposit (lease-id uint))
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender (get tenant lease)) ERR-UNAUTHORIZED)
        (asserts! (not (get deposit-paid lease)) ERR-ALREADY-PAID)
        (asserts! (<= current-block (get lease-end lease)) ERR-LEASE-EXPIRED)

        (try! (stx-transfer? (get deposit-amount lease) tx-sender
            (as-contract tx-sender)
        ))

        (map-set leases { lease-id: lease-id }
            (merge lease {
                deposit-paid: true,
                lease-active: true,
            })
        )

        (map-set deposits { lease-id: lease-id } {
            amount: (get deposit-amount lease),
            paid-at: current-block,
            released-to: none,
            released-at: none,
            dispute-active: false,
        })

        (ok true)
    )
)

(define-public (end-lease (lease-id uint))
    (let ((lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND)))
        (asserts!
            (or (is-eq tx-sender (get landlord lease)) (is-eq tx-sender (get tenant lease)))
            ERR-UNAUTHORIZED
        )
        (asserts! (get lease-active lease) ERR-LEASE-NOT-FOUND)

        (map-set leases { lease-id: lease-id }
            (merge lease { lease-active: false })
        )

        (ok true)
    )
)

(define-public (report-damage
        (lease-id uint)
        (amount-claimed uint)
        (description (string-ascii 500))
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender (get landlord lease)) ERR-UNAUTHORIZED)
        (asserts! (not (get lease-active lease)) ERR-LEASE-ACTIVE)
        (asserts! (> amount-claimed u0) ERR-INVALID-AMOUNT)
        (asserts! (<= amount-claimed (get amount deposit)) ERR-INVALID-AMOUNT)
        (asserts! (is-none (map-get? damage-reports { lease-id: lease-id }))
            ERR-LEASE-EXISTS
        )

        (map-set damage-reports { lease-id: lease-id } {
            reporter: tx-sender,
            amount-claimed: amount-claimed,
            description: description,
            reported-at: current-block,
            approved: false,
            processed: false,
        })

        (ok true)
    )
)

(define-public (approve-damage-claim
        (lease-id uint)
        (approve bool)
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (report (unwrap! (map-get? damage-reports { lease-id: lease-id })
                ERR-LEASE-NOT-FOUND
            ))
        )
        (asserts! (is-eq tx-sender (get tenant lease)) ERR-UNAUTHORIZED)
        (asserts! (not (get processed report)) ERR-ALREADY-RELEASED)

        (map-set damage-reports { lease-id: lease-id }
            (merge report {
                approved: approve,
                processed: true,
            })
        )

        (ok true)
    )
)

(define-public (initiate-dispute
        (lease-id uint)
        (reason (string-ascii 500))
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (current-block stacks-block-height)
        )
        (asserts!
            (or (is-eq tx-sender (get landlord lease)) (is-eq tx-sender (get tenant lease)))
            ERR-UNAUTHORIZED
        )
        (asserts! (not (get lease-active lease)) ERR-LEASE-ACTIVE)
        (asserts! (not (get dispute-active deposit)) ERR-DISPUTE-EXISTS)
        (asserts! (is-none (map-get? disputes { lease-id: lease-id }))
            ERR-DISPUTE-EXISTS
        )

        (map-set disputes { lease-id: lease-id } {
            initiated-by: tx-sender,
            initiated-at: current-block,
            reason: reason,
            resolved: false,
            winner: none,
            resolved-at: none,
        })

        (map-set deposits { lease-id: lease-id }
            (merge deposit { dispute-active: true })
        )

        (ok true)
    )
)

(define-public (resolve-dispute
        (lease-id uint)
        (winner principal)
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (dispute (unwrap! (map-get? disputes { lease-id: lease-id })
                ERR-LEASE-NOT-FOUND
            ))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (get dispute-active deposit) ERR-LEASE-NOT-FOUND)
        (asserts! (not (get resolved dispute)) ERR-ALREADY-RELEASED)
        (asserts!
            (or (is-eq winner (get landlord lease)) (is-eq winner (get tenant lease)))
            ERR-UNAUTHORIZED
        )

        (map-set disputes { lease-id: lease-id }
            (merge dispute {
                resolved: true,
                winner: (some winner),
                resolved-at: (some current-block),
            })
        )

        (map-set deposits { lease-id: lease-id }
            (merge deposit { dispute-active: false })
        )

        (ok true)
    )
)

(define-public (release-deposit (lease-id uint))
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (dispute (map-get? disputes { lease-id: lease-id }))
            (damage-report (map-get? damage-reports { lease-id: lease-id }))
            (current-block stacks-block-height)
            (dispute-deadline (+ (get lease-end lease) (var-get dispute-window)))
        )
        (asserts! (not (get lease-active lease)) ERR-LEASE-ACTIVE)
        (asserts! (not (get deposit-released lease)) ERR-ALREADY-RELEASED)
        (asserts! (not (get dispute-active deposit)) ERR-DISPUTE-EXISTS)

        (if (is-some dispute)
            (let ((dispute-data (unwrap-panic dispute)))
                (asserts! (get resolved dispute-data) ERR-DISPUTE-EXISTS)
                (try! (execute-release lease-id
                    (unwrap-panic (get winner dispute-data))
                ))
            )
            (if (is-some damage-report)
                (let ((report-data (unwrap-panic damage-report)))
                    (asserts! (get processed report-data) ERR-TOO-EARLY)
                    (if (get approved report-data)
                        (try! (release-with-deduction lease-id
                            (get amount-claimed report-data)
                        ))
                        (try! (execute-release lease-id (get tenant lease)))
                    )
                )
                (begin
                    (asserts! (>= current-block dispute-deadline) ERR-TOO-EARLY)
                    (try! (execute-release lease-id (get tenant lease)))
                )
            )
        )

        (ok true)
    )
)

(define-private (execute-release
        (lease-id uint)
        (recipient principal)
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (platform-fee (calculate-platform-fee (get amount deposit)))
            (net-amount (- (get amount deposit) platform-fee))
            (current-block stacks-block-height)
        )
        (try! (as-contract (stx-transfer? net-amount tx-sender recipient)))

        (if (> platform-fee u0)
            (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT-OWNER)))
            true
        )

        (map-set leases { lease-id: lease-id }
            (merge lease { deposit-released: true })
        )

        (map-set deposits { lease-id: lease-id }
            (merge deposit {
                released-to: (some recipient),
                released-at: (some current-block),
            })
        )

        (ok true)
    )
)

(define-private (release-with-deduction
        (lease-id uint)
        (deduction uint)
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (deposit (unwrap! (map-get? deposits { lease-id: lease-id }) ERR-NOT-PAID))
            (tenant-amount (- (get amount deposit) deduction))
            (platform-fee (calculate-platform-fee tenant-amount))
            (tenant-net (- tenant-amount platform-fee))
            (landlord-net (- deduction platform-fee))
            (current-block stacks-block-height)
        )
        (if (> tenant-net u0)
            (try! (as-contract (stx-transfer? tenant-net tx-sender (get tenant lease))))
            true
        )

        (if (> landlord-net u0)
            (try! (as-contract (stx-transfer? landlord-net tx-sender (get landlord lease))))
            true
        )

        (if (> platform-fee u0)
            (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT-OWNER)))
            true
        )

        (map-set leases { lease-id: lease-id }
            (merge lease { deposit-released: true })
        )

        (map-set deposits { lease-id: lease-id }
            (merge deposit {
                released-to: (some (get tenant lease)),
                released-at: (some current-block),
            })
        )

        (ok true)
    )
)

(define-public (set-platform-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (<= new-rate u1000) ERR-INVALID-AMOUNT)
        (var-set platform-fee-rate new-rate)
        (ok true)
    )
)

(define-public (set-dispute-window (new-window uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> new-window u0) ERR-INVALID-AMOUNT)
        (var-set dispute-window new-window)
        (ok true)
    )
)

(define-public (set-min-deposit (new-min uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> new-min u0) ERR-INVALID-AMOUNT)
        (var-set min-deposit new-min)
        (ok true)
    )
)

(define-public (emergency-withdraw (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER)))
        (ok true)
    )
)

(define-public (request-lease-extension
        (lease-id uint)
        (extension-blocks uint)
        (new-monthly-rent uint)
    )
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (current-block stacks-block-height)
        )
        (asserts!
            (or (is-eq tx-sender (get landlord lease)) (is-eq tx-sender (get tenant lease)))
            ERR-UNAUTHORIZED
        )
        (asserts! (get lease-active lease) ERR-LEASE-NOT-FOUND)
        (asserts! (> extension-blocks u0) ERR-INVALID-AMOUNT)
        (asserts! (> new-monthly-rent u0) ERR-INVALID-AMOUNT)
        (asserts! (is-none (map-get? lease-extensions { lease-id: lease-id }))
            ERR-EXTENSION-EXISTS
        )

        (map-set lease-extensions { lease-id: lease-id } {
            requested-by: tx-sender,
            extension-blocks: extension-blocks,
            new-monthly-rent: new-monthly-rent,
            requested-at: current-block,
            landlord-approved: (is-eq tx-sender (get landlord lease)),
            tenant-approved: (is-eq tx-sender (get tenant lease)),
            executed: false,
        })

        (ok true)
    )
)

(define-public (approve-lease-extension (lease-id uint))
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (extension (unwrap! (map-get? lease-extensions { lease-id: lease-id })
                ERR-NO-EXTENSION-PENDING
            ))
            (is-landlord (is-eq tx-sender (get landlord lease)))
            (is-tenant (is-eq tx-sender (get tenant lease)))
        )
        (asserts! (or is-landlord is-tenant) ERR-UNAUTHORIZED)
        (asserts! (not (get executed extension)) ERR-ALREADY-RELEASED)

        (asserts!
            (if is-landlord
                (not (get landlord-approved extension))
                (not (get tenant-approved extension))
            )
            ERR-ALREADY-APPROVED
        )

        (let ((updated-extension (merge extension {
                landlord-approved: (or (get landlord-approved extension) is-landlord),
                tenant-approved: (or (get tenant-approved extension) is-tenant),
            })))
            (map-set lease-extensions { lease-id: lease-id } updated-extension)

            (if (and (get landlord-approved updated-extension) (get tenant-approved updated-extension))
                (try! (execute-lease-extension lease-id))
                true
            )

            (ok true)
        )
    )
)

(define-private (execute-lease-extension (lease-id uint))
    (let (
            (lease (unwrap! (map-get? leases { lease-id: lease-id }) ERR-LEASE-NOT-FOUND))
            (extension (unwrap! (map-get? lease-extensions { lease-id: lease-id })
                ERR-NO-EXTENSION-PENDING
            ))
            (new-lease-end (+ (get lease-end lease) (get extension-blocks extension)))
        )
        (map-set leases { lease-id: lease-id }
            (merge lease {
                lease-end: new-lease-end,
                monthly-rent: (get new-monthly-rent extension),
            })
        )

        (map-set lease-extensions { lease-id: lease-id }
            (merge extension { executed: true })
        )

        (ok true)
    )
)

(define-read-only (preview-deposit-release (lease-id uint))
    (match (map-get? leases { lease-id: lease-id })
        lease (match (map-get? deposits { lease-id: lease-id })
            deposit (let (
                    (deposit-amount (get amount deposit))
                    (platform-fee (calculate-platform-fee deposit-amount))
                    (net-amount (- deposit-amount platform-fee))
                    (damage-report (map-get? damage-reports { lease-id: lease-id }))
                )
                (ok {
                    lease-id: lease-id,
                    total-deposit: deposit-amount,
                    platform-fee: platform-fee,
                    has-damage-report: (is-some damage-report),
                    damage-deduction: (if (is-some damage-report)
                        (get amount-claimed (unwrap-panic damage-report))
                        u0
                    ),
                    tenant-receives: (if (is-some damage-report)
                        (let (
                                (deduction (get amount-claimed (unwrap-panic damage-report)))
                                (tenant-amount (- deposit-amount deduction))
                                (tenant-fee (calculate-platform-fee tenant-amount))
                            )
                            (- tenant-amount tenant-fee)
                        )
                        net-amount
                    ),
                    landlord-receives: (if (is-some damage-report)
                        (let (
                                (deduction (get amount-claimed (unwrap-panic damage-report)))
                                (landlord-fee (calculate-platform-fee deduction))
                            )
                            (- deduction landlord-fee)
                        )
                        u0
                    ),
                })
            )
            (err ERR-NOT-PAID)
        )
        (err ERR-LEASE-NOT-FOUND)
    )
)
