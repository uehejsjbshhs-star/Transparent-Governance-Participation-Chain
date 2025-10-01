;; citizen-engagement-rewards
;; Token incentives for active civic participation and informed voting
;; Manages reward distribution, reputation scoring, and governance token allocation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant token-name "CivicToken")
(define-constant token-symbol "CIVIC")
(define-constant token-decimals u6)
(define-constant total-supply u100000000000000) ;; 100M tokens with 6 decimals

;; Reward amounts
(define-constant vote-reward u100000) ;; 0.1 CIVIC per vote
(define-constant proposal-reward u500000) ;; 0.5 CIVIC per proposal
(define-constant comment-reward u50000) ;; 0.05 CIVIC per comment
(define-constant endorsement-reward u25000) ;; 0.025 CIVIC per endorsement
(define-constant streak-bonus-multiplier u2) ;; 2x bonus for streak maintenance
(define-constant quality-bonus-multiplier u3) ;; 3x bonus for quality contributions

;; Reputation thresholds
(define-constant bronze-threshold u1000)
(define-constant silver-threshold u5000)
(define-constant gold-threshold u15000)
(define-constant platinum-threshold u50000)

;; Time constants
(define-constant blocks-per-week u1008) ;; ~7 days
(define-constant blocks-per-month u4320) ;; ~30 days
(define-constant streak-reset-period u2016) ;; ~14 days without activity

;; Error codes
(define-constant err-insufficient-balance (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-invalid-amount (err u302))
(define-constant err-reward-already-claimed (err u303))
(define-constant err-invalid-activity (err u304))
(define-constant err-cooldown-active (err u305))
(define-constant err-insufficient-reputation (err u306))
(define-constant err-transfer-failed (err u307))
(define-constant err-stake-locked (err u308))
(define-constant err-invalid-tier (err u309))

;; Data Variables
(define-data-var rewards-admin principal contract-owner)
(define-data-var total-rewards-distributed uint u0)
(define-data-var participation-rate uint u0)
(define-data-var reward-pool-balance uint total-supply)
(define-data-var current-season uint u1)
(define-data-var season-start-block uint stacks-block-height)

;; Token balances
(define-map token-balances
    { owner: principal }
    { balance: uint }
)

;; Comprehensive citizen profile with engagement metrics
(define-map citizen-profiles
    { citizen: principal }
    {
        total-earned: uint,
        reputation-score: uint,
        participation-streak: uint,
        last-activity-block: uint,
        votes-cast: uint,
        proposals-submitted: uint,
        comments-made: uint,
        endorsements-given: uint,
        quality-score: uint,
        tier-level: (string-ascii 20),
        seasonal-points: uint,
        lifetime-contributions: uint,
        staked-amount: uint,
        stake-unlock-block: uint
    }
)

;; Activity rewards tracking to prevent double claiming
(define-map activity-rewards
    { citizen: principal, activity-type: (string-ascii 20), activity-id: uint }
    { claimed: bool, reward-amount: uint, claim-block: uint }
)

;; Weekly leaderboards for competitive engagement
(define-map weekly-leaderboard
    { week-id: uint, rank: uint }
    { citizen: principal, points: uint, tier: (string-ascii 20) }
)

;; Seasonal challenges and achievements
(define-map seasonal-challenges
    { season-id: uint, challenge-id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 300),
        target-metric: uint,
        reward-amount: uint,
        start-block: uint,
        end-block: uint,
        participants: uint,
        completed-by: uint
    }
)

;; Challenge participation tracking
(define-map challenge-participation
    { citizen: principal, season-id: uint, challenge-id: uint }
    {
        current-progress: uint,
        is-completed: bool,
        completion-block: uint,
        reward-claimed: bool
    }
)

;; Staking rewards for long-term commitment
(define-map staking-rewards
    { citizen: principal }
    {
        staked-amount: uint,
        stake-start-block: uint,
        lock-duration: uint,
        accumulated-rewards: uint,
        last-claim-block: uint
    }
)

;; Governance voting with token weight
(define-map governance-proposals
    { proposal-id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        proposer: principal,
        yes-votes: uint,
        no-votes: uint,
        start-block: uint,
        end-block: uint,
        minimum-quorum: uint,
        is-executed: bool
    }
)

(define-map governance-votes
    { proposal-id: uint, voter: principal }
    { vote: bool, vote-weight: uint, stacks-block-height: uint }
)

;; Public Functions

;; Initialize citizen profile when they first engage
(define-public (initialize-citizen-profile (citizen principal))
    (let (
        (existing-profile (map-get? citizen-profiles { citizen: citizen }))
    )
        (if (is-none existing-profile)
            (begin
                (map-set citizen-profiles
                    { citizen: citizen }
                    {
                        total-earned: u0,
                        reputation-score: u100, ;; Starting reputation
                        participation-streak: u0,
                        last-activity-block: stacks-block-height,
                        votes-cast: u0,
                        proposals-submitted: u0,
                        comments-made: u0,
                        endorsements-given: u0,
                        quality-score: u50, ;; Starting quality score
                        tier-level: "Bronze",
                        seasonal-points: u0,
                        lifetime-contributions: u0,
                        staked-amount: u0,
                        stake-unlock-block: u0
                    }
                )
                (map-set token-balances { owner: citizen } { balance: u0 })
                (ok true)
            )
            (ok false) ;; Already initialized
        )
    )
)

;; Reward civic participation activities
(define-public (reward-activity
    (citizen principal)
    (activity-type (string-ascii 20))
    (activity-id uint)
    (quality-multiplier uint)
    )
    (let (
        (citizen-data (unwrap! (map-get? citizen-profiles { citizen: citizen }) 
                               (begin (try! (initialize-citizen-profile citizen))
                                      (unwrap-panic (map-get? citizen-profiles { citizen: citizen })))))
        (existing-reward (map-get? activity-rewards { citizen: citizen, activity-type: activity-type, activity-id: activity-id }))
        (base-reward (get-activity-base-reward activity-type))
        (streak-multiplier (calculate-streak-multiplier citizen-data))
        (quality-multiplier-capped (min-uint quality-multiplier quality-bonus-multiplier))
        (final-reward (* (* base-reward streak-multiplier) quality-multiplier-capped))
        (current-balance (default-to { balance: u0 } (map-get? token-balances { owner: citizen })))
    )
        ;; Check if reward already claimed
        (asserts! (is-none existing-reward) err-reward-already-claimed)
        (asserts! (> final-reward u0) err-invalid-amount)
        (asserts! (>= (var-get reward-pool-balance) final-reward) err-insufficient-balance)
        
        ;; Record the reward claim
        (map-set activity-rewards
            { citizen: citizen, activity-type: activity-type, activity-id: activity-id }
            { claimed: true, reward-amount: final-reward, claim-block: stacks-block-height }
        )
        
        ;; Update citizen profile with activity
        (let (
            (updated-profile (update-citizen-activity-stats citizen-data activity-type quality-multiplier-capped))
            (new-reputation (+ (get reputation-score updated-profile) (/ final-reward u1000)))
            (new-tier (calculate-tier-level new-reputation))
        )
            (map-set citizen-profiles
                { citizen: citizen }
                (merge updated-profile {
                    total-earned: (+ (get total-earned updated-profile) final-reward),
                    reputation-score: new-reputation,
                    last-activity-block: stacks-block-height,
                    participation-streak: (update-participation-streak citizen-data),
                    tier-level: new-tier,
                    seasonal-points: (+ (get seasonal-points updated-profile) (/ final-reward u100)),
                    lifetime-contributions: (+ (get lifetime-contributions updated-profile) u1)
                })
            )
        )
        
        ;; Update token balance
        (map-set token-balances
            { owner: citizen }
            { balance: (+ (get balance current-balance) final-reward) }
        )
        
        ;; Update global statistics
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) final-reward))
        (var-set reward-pool-balance (- (var-get reward-pool-balance) final-reward))
        
        (ok final-reward)
    )
)

;; Stake tokens for additional rewards and governance weight
(define-public (stake-tokens (amount uint) (lock-duration uint))
    (let (
        (citizen-data (unwrap! (map-get? citizen-profiles { citizen: tx-sender }) err-unauthorized))
        (current-balance (default-to { balance: u0 } (map-get? token-balances { owner: tx-sender })))
        (min-lock-duration blocks-per-month) ;; Minimum 30 days
        (max-lock-duration (* blocks-per-month u12)) ;; Maximum 12 months
        (unlock-block (+ stacks-block-height lock-duration))
    )
        (asserts! (>= (get balance current-balance) amount) err-insufficient-balance)
        (asserts! (and (>= lock-duration min-lock-duration) (<= lock-duration max-lock-duration)) err-invalid-amount)
        (asserts! (is-eq (get staked-amount citizen-data) u0) err-stake-locked) ;; Only one stake at a time
        
        ;; Update balances
        (map-set token-balances
            { owner: tx-sender }
            { balance: (- (get balance current-balance) amount) }
        )
        
        ;; Update citizen profile
        (map-set citizen-profiles
            { citizen: tx-sender }
            (merge citizen-data {
                staked-amount: amount,
                stake-unlock-block: unlock-block
            })
        )
        
        ;; Initialize staking rewards
        (map-set staking-rewards
            { citizen: tx-sender }
            {
                staked-amount: amount,
                stake-start-block: stacks-block-height,
                lock-duration: lock-duration,
                accumulated-rewards: u0,
                last-claim-block: stacks-block-height
            }
        )
        
        (ok unlock-block)
    )
)

;; Claim staking rewards without unstaking
(define-public (claim-staking-rewards)
    (let (
        (staking-data (unwrap! (map-get? staking-rewards { citizen: tx-sender }) err-unauthorized))
        (citizen-data (unwrap! (map-get? citizen-profiles { citizen: tx-sender }) err-unauthorized))
        (current-balance (default-to { balance: u0 } (map-get? token-balances { owner: tx-sender })))
        (blocks-staked (- stacks-block-height (get last-claim-block staking-data)))
        (staking-reward (calculate-staking-reward (get staked-amount staking-data) blocks-staked (get lock-duration staking-data)))
    )
        (asserts! (> staking-reward u0) err-invalid-amount)
        (asserts! (>= (var-get reward-pool-balance) staking-reward) err-insufficient-balance)
        
        ;; Update staking record
        (map-set staking-rewards
            { citizen: tx-sender }
            (merge staking-data {
                accumulated-rewards: (+ (get accumulated-rewards staking-data) staking-reward),
                last-claim-block: stacks-block-height
            })
        )
        
        ;; Credit tokens
        (map-set token-balances
            { owner: tx-sender }
            { balance: (+ (get balance current-balance) staking-reward) }
        )
        
        ;; Update global statistics
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) staking-reward))
        (var-set reward-pool-balance (- (var-get reward-pool-balance) staking-reward))
        
        (ok staking-reward)
    )
)

;; Unstake tokens after lock period
(define-public (unstake-tokens)
    (let (
        (citizen-data (unwrap! (map-get? citizen-profiles { citizen: tx-sender }) err-unauthorized))
        (staking-data (unwrap! (map-get? staking-rewards { citizen: tx-sender }) err-unauthorized))
        (current-balance (default-to { balance: u0 } (map-get? token-balances { owner: tx-sender })))
        (staked-amount (get staked-amount citizen-data))
    )
        (asserts! (> staked-amount u0) err-invalid-amount)
        (asserts! (>= stacks-block-height (get stake-unlock-block citizen-data)) err-stake-locked)
        
        ;; Claim any pending rewards first
        (try! (claim-staking-rewards))
        
        ;; Return staked tokens
        (let ((updated-balance (default-to { balance: u0 } (map-get? token-balances { owner: tx-sender }))))
            (map-set token-balances
                { owner: tx-sender }
                { balance: (+ (get balance updated-balance) staked-amount) }
            )
        )
        
        ;; Clear staking data
        (map-set citizen-profiles
            { citizen: tx-sender }
            (merge citizen-data {
                staked-amount: u0,
                stake-unlock-block: u0
            })
        )
        
        (map-delete staking-rewards { citizen: tx-sender })
        
        (ok staked-amount)
    )
)

;; Transfer tokens between citizens
(define-public (transfer (recipient principal) (amount uint))
    (let (
        (sender-balance (default-to { balance: u0 } (map-get? token-balances { owner: tx-sender })))
        (recipient-balance (default-to { balance: u0 } (map-get? token-balances { owner: recipient })))
    )
        (asserts! (>= (get balance sender-balance) amount) err-insufficient-balance)
        (asserts! (> amount u0) err-invalid-amount)
        
        ;; Update balances
        (map-set token-balances
            { owner: tx-sender }
            { balance: (- (get balance sender-balance) amount) }
        )
        
        (map-set token-balances
            { owner: recipient }
            { balance: (+ (get balance recipient-balance) amount) }
        )
        
        (ok amount)
    )
)

;; Administrative functions
(define-public (create-seasonal-challenge
    (challenge-id uint)
    (title (string-ascii 100))
    (description (string-ascii 300))
    (target-metric uint)
    (reward-amount uint)
    (duration uint)
    )
    (let (
        (current-season-id (var-get current-season))
        (end-block (+ stacks-block-height duration))
    )
        (asserts! (is-eq tx-sender (var-get rewards-admin)) err-unauthorized)
        (asserts! (>= (var-get reward-pool-balance) reward-amount) err-insufficient-balance)
        
        (map-set seasonal-challenges
            { season-id: current-season-id, challenge-id: challenge-id }
            {
                title: title,
                description: description,
                target-metric: target-metric,
                reward-amount: reward-amount,
                start-block: stacks-block-height,
                end-block: end-block,
                participants: u0,
                completed-by: u0
            }
        )
        
        (ok challenge-id)
    )
)

;; Read-only functions

(define-read-only (get-citizen-profile (citizen principal))
    (map-get? citizen-profiles { citizen: citizen })
)

(define-read-only (get-token-balance (owner principal))
    (default-to { balance: u0 } (map-get? token-balances { owner: owner }))
)

(define-read-only (get-activity-reward-status (citizen principal) (activity-type (string-ascii 20)) (activity-id uint))
    (map-get? activity-rewards { citizen: citizen, activity-type: activity-type, activity-id: activity-id })
)

(define-read-only (get-staking-info (citizen principal))
    (map-get? staking-rewards { citizen: citizen })
)

(define-read-only (get-seasonal-challenge (season-id uint) (challenge-id uint))
    (map-get? seasonal-challenges { season-id: season-id, challenge-id: challenge-id })
)

(define-read-only (get-total-rewards-distributed)
    (var-get total-rewards-distributed)
)

(define-read-only (get-reward-pool-balance)
    (var-get reward-pool-balance)
)

(define-read-only (calculate-governance-weight (citizen principal))
    (match (map-get? citizen-profiles { citizen: citizen })
        citizen-data
            (let (
                (base-balance (get balance (default-to { balance: u0 } (map-get? token-balances { owner: citizen }))))
                (staked-amount (get staked-amount citizen-data))
                (reputation-bonus (/ (get reputation-score citizen-data) u100))
            )
                (+ base-balance staked-amount reputation-bonus)
            )
        u0
    )
)

;; Private helper functions

(define-private (min-uint (a uint) (b uint))
    (if (<= a b) a b)
)

(define-private (get-activity-base-reward (activity-type (string-ascii 20)))
    (if (is-eq activity-type "vote")
        vote-reward
        (if (is-eq activity-type "proposal")
            proposal-reward
            (if (is-eq activity-type "comment")
                comment-reward
                (if (is-eq activity-type "endorsement")
                    endorsement-reward
                    u0))))
)

(define-private (calculate-streak-multiplier (citizen-data (tuple (total-earned uint) (reputation-score uint) (participation-streak uint) (last-activity-block uint) (votes-cast uint) (proposals-submitted uint) (comments-made uint) (endorsements-given uint) (quality-score uint) (tier-level (string-ascii 20)) (seasonal-points uint) (lifetime-contributions uint) (staked-amount uint) (stake-unlock-block uint))))
    (let (
        (blocks-since-activity (- stacks-block-height (get last-activity-block citizen-data)))
        (current-streak (get participation-streak citizen-data))
    )
        (if (< blocks-since-activity streak-reset-period)
            (if (>= current-streak u7)
                streak-bonus-multiplier
                u1)
            u1) ;; Reset multiplier if too much time passed
    )
)

(define-private (update-citizen-activity-stats (citizen-data (tuple (total-earned uint) (reputation-score uint) (participation-streak uint) (last-activity-block uint) (votes-cast uint) (proposals-submitted uint) (comments-made uint) (endorsements-given uint) (quality-score uint) (tier-level (string-ascii 20)) (seasonal-points uint) (lifetime-contributions uint) (staked-amount uint) (stake-unlock-block uint))) (activity-type (string-ascii 20)) (quality-multiplier uint))
    (let (
        (quality-bonus (if (>= quality-multiplier u2) u5 u0))
    )
        (if (is-eq activity-type "vote")
            (merge citizen-data {
                votes-cast: (+ (get votes-cast citizen-data) u1),
                quality-score: (min-uint (+ (get quality-score citizen-data) quality-bonus) u100)
            })
            (if (is-eq activity-type "proposal")
                (merge citizen-data {
                    proposals-submitted: (+ (get proposals-submitted citizen-data) u1),
                    quality-score: (min-uint (+ (get quality-score citizen-data) quality-bonus) u100)
                })
                (if (is-eq activity-type "comment")
                    (merge citizen-data {
                        comments-made: (+ (get comments-made citizen-data) u1),
                        quality-score: (min-uint (+ (get quality-score citizen-data) quality-bonus) u100)
                    })
                    (if (is-eq activity-type "endorsement")
                        (merge citizen-data {
                            endorsements-given: (+ (get endorsements-given citizen-data) u1),
                            quality-score: (min-uint (+ (get quality-score citizen-data) quality-bonus) u100)
                        })
                        citizen-data))))
    )
)

(define-private (update-participation-streak (citizen-data (tuple (total-earned uint) (reputation-score uint) (participation-streak uint) (last-activity-block uint) (votes-cast uint) (proposals-submitted uint) (comments-made uint) (endorsements-given uint) (quality-score uint) (tier-level (string-ascii 20)) (seasonal-points uint) (lifetime-contributions uint) (staked-amount uint) (stake-unlock-block uint))))
    (let (
        (blocks-since-activity (- stacks-block-height (get last-activity-block citizen-data)))
    )
        (if (< blocks-since-activity blocks-per-week)
            (+ (get participation-streak citizen-data) u1)
            u1) ;; Reset streak if more than a week passed
    )
)

(define-private (calculate-tier-level (reputation uint))
    (if (>= reputation platinum-threshold)
        "Platinum"
        (if (>= reputation gold-threshold)
            "Gold"
            (if (>= reputation silver-threshold)
                "Silver"
                "Bronze")))
)

(define-private (calculate-staking-reward (staked-amount uint) (blocks-staked uint) (lock-duration uint))
    (let (
        (base-rate u10) ;; Base APY equivalent per block
        (lock-bonus (if (>= lock-duration (* blocks-per-month u6))
                       u2 ;; 2x bonus for 6+ month locks
                       u1))
        (time-factor (/ blocks-staked blocks-per-month))
    )
        (/ (* (* staked-amount base-rate) lock-bonus) u1000000) ;; Normalize reward calculation
    )
)

