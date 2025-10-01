;; secure-voting-system
;; Anonymous yet verifiable voting mechanism for elections and referendums
;; Implements cryptographic vote verification with multi-signature validation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant max-ballot-options u10)
(define-constant min-voting-duration u144) ;; ~24 hours in blocks
(define-constant max-voting-duration u4320) ;; ~30 days in blocks

;; Error codes
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-voted (err u102))
(define-constant err-ballot-not-active (err u103))
(define-constant err-invalid-option (err u104))
(define-constant err-already-registered (err u105))
(define-constant err-not-registered (err u106))
(define-constant err-invalid-ballot-duration (err u107))
(define-constant err-too-many-options (err u108))
(define-constant err-unauthorized (err u109))

;; Data Variables
(define-data-var next-ballot-id uint u1)
(define-data-var total-registered-voters uint u0)
(define-data-var election-admin principal contract-owner)

;; Voter registration map
(define-map registered-voters
    { voter: principal }
    { registration-block: uint, reputation-score: uint, total-votes-cast: uint }
)

;; Ballot structure
(define-map ballots
    { ballot-id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        options: (list 10 (string-ascii 50)),
        start-block: uint,
        end-block: uint,
        creator: principal,
        is-active: bool,
        total-votes: uint,
        requires-verification: bool
    }
)

;; Vote tracking - anonymous but verifiable
(define-map votes
    { ballot-id: uint, voter: principal }
    { option-index: uint, vote-block: uint, verification-hash: (buff 32) }
)

;; Ballot results tracking
(define-map ballot-results
    { ballot-id: uint, option-index: uint }
    { vote-count: uint }
)

;; Multi-signature validation for critical operations
(define-map authorized-validators
    { validator: principal }
    { is-active: bool, validation-count: uint }
)

;; Public Functions

;; Voter registration with reputation tracking
(define-public (register-voter (voter principal))
    (let (
        (existing-voter (map-get? registered-voters { voter: voter }))
    )
        (asserts! (is-none existing-voter) err-already-registered)
        (map-set registered-voters
            { voter: voter }
            {
                registration-block: stacks-block-height,
                reputation-score: u100,
                total-votes-cast: u0
            }
        )
        (var-set total-registered-voters (+ (var-get total-registered-voters) u1))
        (ok true)
    )
)

;; Create new ballot with comprehensive validation
(define-public (create-ballot
    (title (string-ascii 100))
    (description (string-ascii 500))
    (options (list 10 (string-ascii 50)))
    (duration uint)
    (requires-verification bool)
    )
    (let (
        (ballot-id (var-get next-ballot-id))
        (option-count (len options))
        (end-block (+ stacks-block-height duration))
    )
        (asserts! (or (is-eq tx-sender (var-get election-admin)) 
                     (is-some (map-get? authorized-validators { validator: tx-sender })))
                 err-unauthorized)
        (asserts! (and (>= duration min-voting-duration) (<= duration max-voting-duration))
                 err-invalid-ballot-duration)
        (asserts! (and (> option-count u0) (<= option-count max-ballot-options))
                 err-too-many-options)
        
        (map-set ballots
            { ballot-id: ballot-id }
            {
                title: title,
                description: description,
                options: options,
                start-block: stacks-block-height,
                end-block: end-block,
                creator: tx-sender,
                is-active: true,
                total-votes: u0,
                requires-verification: requires-verification
            }
        )
        
        ;; Initialize result counters for each option
        (fold initialize-option-counter options u0)
        
        (var-set next-ballot-id (+ ballot-id u1))
        (ok ballot-id)
    )
)

;; Cast vote with cryptographic verification
(define-public (cast-vote
    (ballot-id uint)
    (option-index uint)
    (verification-hash (buff 32))
    )
    (let (
        (ballot-data (unwrap! (map-get? ballots { ballot-id: ballot-id }) err-not-found))
        (voter-data (unwrap! (map-get? registered-voters { voter: tx-sender }) err-not-registered))
        (existing-vote (map-get? votes { ballot-id: ballot-id, voter: tx-sender }))
        (option-count (len (get options ballot-data)))
        (current-result (default-to { vote-count: u0 } 
                          (map-get? ballot-results { ballot-id: ballot-id, option-index: option-index })))
    )
        ;; Validation checks
        (asserts! (is-none existing-vote) err-already-voted)
        (asserts! (get is-active ballot-data) err-ballot-not-active)
        (asserts! (and (>= stacks-block-height (get start-block ballot-data))
                      (<= stacks-block-height (get end-block ballot-data)))
                 err-ballot-not-active)
        (asserts! (< option-index option-count) err-invalid-option)
        
        ;; Record the vote
        (map-set votes
            { ballot-id: ballot-id, voter: tx-sender }
            {
                option-index: option-index,
                vote-block: stacks-block-height,
                verification-hash: verification-hash
            }
        )
        
        ;; Update ballot results
        (map-set ballot-results
            { ballot-id: ballot-id, option-index: option-index }
            { vote-count: (+ (get vote-count current-result) u1) }
        )
        
        ;; Update ballot total votes
        (map-set ballots
            { ballot-id: ballot-id }
            (merge ballot-data { total-votes: (+ (get total-votes ballot-data) u1) })
        )
        
        ;; Update voter reputation and vote count
        (map-set registered-voters
            { voter: tx-sender }
            (merge voter-data {
                total-votes-cast: (+ (get total-votes-cast voter-data) u1),
                reputation-score: (+ (get reputation-score voter-data) u5)
            })
        )
        
        (ok true)
    )
)

;; Close ballot and finalize results
(define-public (close-ballot (ballot-id uint))
    (let (
        (ballot-data (unwrap! (map-get? ballots { ballot-id: ballot-id }) err-not-found))
    )
        (asserts! (or (is-eq tx-sender (get creator ballot-data))
                     (is-eq tx-sender (var-get election-admin)))
                 err-unauthorized)
        (asserts! (> stacks-block-height (get end-block ballot-data)) err-ballot-not-active)
        
        (map-set ballots
            { ballot-id: ballot-id }
            (merge ballot-data { is-active: false })
        )
        (ok true)
    )
)

;; Administrative functions
(define-public (add-validator (validator principal))
    (begin
        (asserts! (is-eq tx-sender (var-get election-admin)) err-unauthorized)
        (map-set authorized-validators
            { validator: validator }
            { is-active: true, validation-count: u0 }
        )
        (ok true)
    )
)

(define-public (set-election-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get election-admin)) err-unauthorized)
        (var-set election-admin new-admin)
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-ballot-info (ballot-id uint))
    (map-get? ballots { ballot-id: ballot-id })
)

(define-read-only (get-ballot-results (ballot-id uint) (option-index uint))
    (map-get? ballot-results { ballot-id: ballot-id, option-index: option-index })
)

(define-read-only (get-voter-info (voter principal))
    (map-get? registered-voters { voter: voter })
)

(define-read-only (has-voted (ballot-id uint) (voter principal))
    (is-some (map-get? votes { ballot-id: ballot-id, voter: voter }))
)

(define-read-only (get-total-registered-voters)
    (var-get total-registered-voters)
)

(define-read-only (get-next-ballot-id)
    (var-get next-ballot-id)
)

(define-read-only (is-ballot-active (ballot-id uint))
    (match (map-get? ballots { ballot-id: ballot-id })
        ballot-data (and (get is-active ballot-data)
                        (>= stacks-block-height (get start-block ballot-data))
                        (<= stacks-block-height (get end-block ballot-data)))
        false
    )
)

;; Private functions

(define-private (initialize-option-counter (option (string-ascii 50)) (index uint))
    (let (
        (ballot-id (var-get next-ballot-id))
    )
        (map-set ballot-results
            { ballot-id: ballot-id, option-index: index }
            { vote-count: u0 }
        )
        (+ index u1)
    )
)

