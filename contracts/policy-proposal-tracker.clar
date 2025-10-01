;; policy-proposal-tracker
;; Transparent lifecycle tracking of legislative proposals from draft to implementation
;; Handles public comment collection, amendment history, and stakeholder engagement

;; Constants
(define-constant contract-owner tx-sender)
(define-constant max-proposal-title-length u200)
(define-constant max-proposal-description-length u2000)
(define-constant max-comment-length u500)
(define-constant max-amendments u50)
(define-constant min-review-period u1440) ;; ~10 days in blocks

;; Error codes
(define-constant err-not-found (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-invalid-stage (err u202))
(define-constant err-proposal-closed (err u203))
(define-constant err-invalid-input (err u204))
(define-constant err-already-voted (err u205))
(define-constant err-insufficient-support (err u206))
(define-constant err-review-period-active (err u207))
(define-constant err-max-amendments-reached (err u208))
(define-constant err-duplicate-endorsement (err u209))

;; Proposal stages
(define-constant stage-draft u0)
(define-constant stage-review u1)
(define-constant stage-voting u2)
(define-constant stage-approved u3)
(define-constant stage-implementation u4)
(define-constant stage-completed u5)
(define-constant stage-rejected u6)

;; Data Variables
(define-data-var next-proposal-id uint u1)
(define-data-var governance-admin principal contract-owner)
(define-data-var min-endorsements-required uint u10)
(define-data-var proposal-fee uint u100) ;; Fee in microSTX

;; Proposal structure with comprehensive tracking
(define-map proposals
    { proposal-id: uint }
    {
        title: (string-ascii 200),
        description: (string-ascii 2000),
        proposer: principal,
        stage: uint,
        created-at: uint,
        updated-at: uint,
        review-deadline: uint,
        voting-deadline: uint,
        implementation-deadline: uint,
        total-comments: uint,
        total-amendments: uint,
        endorsement-count: uint,
        support-votes: uint,
        oppose-votes: uint,
        is-active: bool,
        required-majority: uint,
        category: (string-ascii 50)
    }
)

;; Public comments on proposals
(define-map proposal-comments
    { proposal-id: uint, comment-id: uint }
    {
        commenter: principal,
        content: (string-ascii 500),
        timestamp: uint,
        is-public: bool,
        sentiment: (string-ascii 10) ;; "support", "oppose", "neutral"
    }
)

;; Amendment tracking for proposal versions
(define-map proposal-amendments
    { proposal-id: uint, amendment-id: uint }
    {
        amended-by: principal,
        description: (string-ascii 500),
        changes-made: (string-ascii 1000),
        timestamp: uint,
        approval-status: (string-ascii 20)
    }
)

;; Endorsements from stakeholders
(define-map proposal-endorsements
    { proposal-id: uint, endorser: principal }
    {
        endorsement-type: (string-ascii 20), ;; "citizen", "official", "organization"
        timestamp: uint,
        weight: uint
    }
)

;; Voting records for proposals
(define-map proposal-votes
    { proposal-id: uint, voter: principal }
    {
        vote: (string-ascii 10), ;; "support", "oppose", "abstain"
        timestamp: uint,
        reasoning: (string-ascii 300)
    }
)

;; Implementation progress tracking
(define-map implementation-progress
    { proposal-id: uint }
    {
        milestones-completed: uint,
        total-milestones: uint,
        current-phase: (string-ascii 100),
        progress-percentage: uint,
        last-update: uint,
        responsible-party: principal
    }
)

;; Stakeholder categories with different voting weights
(define-map stakeholder-categories
    { stakeholder: principal }
    {
        category: (string-ascii 20), ;; "citizen", "official", "expert", "organization"
        voting-weight: uint,
        registration-date: uint,
        verification-status: bool
    }
)

;; Public Functions

;; Submit a new policy proposal
(define-public (submit-proposal
    (title (string-ascii 200))
    (description (string-ascii 2000))
    (category (string-ascii 50))
    (required-majority uint)
    (implementation-timeline uint)
    )
    (let (
        (proposal-id (var-get next-proposal-id))
        (review-deadline (+ stacks-block-height min-review-period))
    )
        ;; Input validation
        (asserts! (and (> (len title) u0) (<= (len title) max-proposal-title-length)) err-invalid-input)
        (asserts! (and (> (len description) u0) (<= (len description) max-proposal-description-length)) err-invalid-input)
        (asserts! (and (>= required-majority u51) (<= required-majority u100)) err-invalid-input)
        
        ;; Create the proposal
        (map-set proposals
            { proposal-id: proposal-id }
            {
                title: title,
                description: description,
                proposer: tx-sender,
                stage: stage-draft,
                created-at: stacks-block-height,
                updated-at: stacks-block-height,
                review-deadline: review-deadline,
                voting-deadline: u0,
                implementation-deadline: (+ stacks-block-height implementation-timeline),
                total-comments: u0,
                total-amendments: u0,
                endorsement-count: u0,
                support-votes: u0,
                oppose-votes: u0,
                is-active: true,
                required-majority: required-majority,
                category: category
            }
        )
        
        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
    )
)

;; Add public comment to proposal
(define-public (add-comment
    (proposal-id uint)
    (content (string-ascii 500))
    (sentiment (string-ascii 10))
    )
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (comment-id (+ (get total-comments proposal-data) u1))
    )
        (asserts! (get is-active proposal-data) err-proposal-closed)
        (asserts! (and (> (len content) u0) (<= (len content) max-comment-length)) err-invalid-input)
        
        ;; Add the comment
        (map-set proposal-comments
            { proposal-id: proposal-id, comment-id: comment-id }
            {
                commenter: tx-sender,
                content: content,
                timestamp: stacks-block-height,
                is-public: true,
                sentiment: sentiment
            }
        )
        
        ;; Update proposal comment count
        (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal-data {
                total-comments: comment-id,
                updated-at: stacks-block-height
            })
        )
        
        (ok comment-id)
    )
)

;; Submit amendment to proposal
(define-public (submit-amendment
    (proposal-id uint)
    (description (string-ascii 500))
    (changes-made (string-ascii 1000))
    )
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (amendment-id (+ (get total-amendments proposal-data) u1))
    )
        (asserts! (get is-active proposal-data) err-proposal-closed)
        (asserts! (< (get total-amendments proposal-data) max-amendments) err-max-amendments-reached)
        (asserts! (is-eq (get stage proposal-data) stage-review) err-invalid-stage)
        
        ;; Submit amendment
        (map-set proposal-amendments
            { proposal-id: proposal-id, amendment-id: amendment-id }
            {
                amended-by: tx-sender,
                description: description,
                changes-made: changes-made,
                timestamp: stacks-block-height,
                approval-status: "pending"
            }
        )
        
        ;; Update proposal amendment count
        (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal-data {
                total-amendments: amendment-id,
                updated-at: stacks-block-height
            })
        )
        
        (ok amendment-id)
    )
)

;; Endorse a proposal
(define-public (endorse-proposal
    (proposal-id uint)
    (endorsement-type (string-ascii 20))
    )
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (existing-endorsement (map-get? proposal-endorsements { proposal-id: proposal-id, endorser: tx-sender }))
        (stakeholder-data (default-to { category: "citizen", voting-weight: u1, registration-date: stacks-block-height, verification-status: false }
                                      (map-get? stakeholder-categories { stakeholder: tx-sender })))
    )
        (asserts! (get is-active proposal-data) err-proposal-closed)
        (asserts! (is-none existing-endorsement) err-duplicate-endorsement)
        
        ;; Record endorsement
        (map-set proposal-endorsements
            { proposal-id: proposal-id, endorser: tx-sender }
            {
                endorsement-type: endorsement-type,
                timestamp: stacks-block-height,
                weight: (get voting-weight stakeholder-data)
            }
        )
        
        ;; Update endorsement count
        (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal-data {
                endorsement-count: (+ (get endorsement-count proposal-data) u1),
                updated-at: stacks-block-height
            })
        )
        
        (ok true)
    )
)

;; Vote on proposal during voting stage
(define-public (vote-on-proposal
    (proposal-id uint)
    (vote (string-ascii 10))
    (reasoning (string-ascii 300))
    )
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (existing-vote (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender }))
        (stakeholder-data (default-to { category: "citizen", voting-weight: u1, registration-date: stacks-block-height, verification-status: false }
                                      (map-get? stakeholder-categories { stakeholder: tx-sender })))
    )
        (asserts! (get is-active proposal-data) err-proposal-closed)
        (asserts! (is-eq (get stage proposal-data) stage-voting) err-invalid-stage)
        (asserts! (is-none existing-vote) err-already-voted)
        (asserts! (<= stacks-block-height (get voting-deadline proposal-data)) err-invalid-stage)
        
        ;; Record vote
        (map-set proposal-votes
            { proposal-id: proposal-id, voter: tx-sender }
            {
                vote: vote,
                timestamp: stacks-block-height,
                reasoning: reasoning
            }
        )
        
        ;; Update vote counts based on vote type
        (let (
            (updated-proposal
                (if (is-eq vote "support")
                    (merge proposal-data {
                        support-votes: (+ (get support-votes proposal-data) (get voting-weight stakeholder-data)),
                        updated-at: stacks-block-height
                    })
                    (if (is-eq vote "oppose")
                        (merge proposal-data {
                            oppose-votes: (+ (get oppose-votes proposal-data) (get voting-weight stakeholder-data)),
                            updated-at: stacks-block-height
                        })
                        (merge proposal-data { updated-at: stacks-block-height })
                    )
                )
            )
        )
            (map-set proposals { proposal-id: proposal-id } updated-proposal)
            (ok true)
        )
    )
)

;; Advance proposal to next stage
(define-public (advance-proposal-stage (proposal-id uint))
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (current-stage (get stage proposal-data))
        (total-votes (+ (get support-votes proposal-data) (get oppose-votes proposal-data)))
        (support-percentage (if (> total-votes u0)
                               (/ (* (get support-votes proposal-data) u100) total-votes)
                               u0))
    )
        (asserts! (or (is-eq tx-sender (var-get governance-admin))
                     (is-eq tx-sender (get proposer proposal-data)))
                 err-unauthorized)
        (asserts! (get is-active proposal-data) err-proposal-closed)
        
        ;; Stage transition logic
        (let (
            (next-stage
                (if (is-eq current-stage stage-draft)
                    (if (>= (get endorsement-count proposal-data) (var-get min-endorsements-required))
                        stage-review
                        current-stage)
                    (if (is-eq current-stage stage-review)
                        (if (> stacks-block-height (get review-deadline proposal-data))
                            stage-voting
                            current-stage)
                        (if (is-eq current-stage stage-voting)
                            (if (>= support-percentage (get required-majority proposal-data))
                                stage-approved
                                stage-rejected)
                            (if (is-eq current-stage stage-approved)
                                stage-implementation
                                current-stage)))))
            (voting-deadline (if (is-eq next-stage stage-voting)
                                (+ stacks-block-height u2016) ;; ~14 days voting period
                                (get voting-deadline proposal-data)))
        )
            (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal-data {
                    stage: next-stage,
                    voting-deadline: voting-deadline,
                    updated-at: stacks-block-height,
                    is-active: (not (or (is-eq next-stage stage-completed) (is-eq next-stage stage-rejected)))
                })
            )
            (ok next-stage)
        )
    )
)

;; Administrative functions
(define-public (register-stakeholder
    (stakeholder principal)
    (category (string-ascii 20))
    (voting-weight uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get governance-admin)) err-unauthorized)
        (map-set stakeholder-categories
            { stakeholder: stakeholder }
            {
                category: category,
                voting-weight: voting-weight,
                registration-date: stacks-block-height,
                verification-status: true
            }
        )
        (ok true)
    )
)

(define-public (update-implementation-progress
    (proposal-id uint)
    (milestones-completed uint)
    (total-milestones uint)
    (current-phase (string-ascii 100))
    )
    (let (
        (proposal-data (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-not-found))
        (progress-percentage (if (> total-milestones u0)
                               (/ (* milestones-completed u100) total-milestones)
                               u0))
    )
        (asserts! (is-eq (get stage proposal-data) stage-implementation) err-invalid-stage)
        (asserts! (or (is-eq tx-sender (var-get governance-admin))
                     (is-eq tx-sender (get proposer proposal-data)))
                 err-unauthorized)
        
        (map-set implementation-progress
            { proposal-id: proposal-id }
            {
                milestones-completed: milestones-completed,
                total-milestones: total-milestones,
                current-phase: current-phase,
                progress-percentage: progress-percentage,
                last-update: stacks-block-height,
                responsible-party: tx-sender
            }
        )
        
        ;; Mark as completed if all milestones are done
        (if (is-eq milestones-completed total-milestones)
            (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal-data {
                    stage: stage-completed,
                    is-active: false,
                    updated-at: stacks-block-height
                })
            )
            true
        )
        
        (ok progress-percentage)
    )
)

;; Read-only functions

(define-read-only (get-proposal-info (proposal-id uint))
    (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-proposal-comment (proposal-id uint) (comment-id uint))
    (map-get? proposal-comments { proposal-id: proposal-id, comment-id: comment-id })
)

(define-read-only (get-proposal-amendment (proposal-id uint) (amendment-id uint))
    (map-get? proposal-amendments { proposal-id: proposal-id, amendment-id: amendment-id })
)

(define-read-only (get-implementation-progress (proposal-id uint))
    (map-get? implementation-progress { proposal-id: proposal-id })
)

(define-read-only (get-stakeholder-info (stakeholder principal))
    (map-get? stakeholder-categories { stakeholder: stakeholder })
)

(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
    (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-next-proposal-id)
    (var-get next-proposal-id)
)

(define-read-only (calculate-proposal-support-ratio (proposal-id uint))
    (match (map-get? proposals { proposal-id: proposal-id })
        proposal-data
            (let (
                (total-votes (+ (get support-votes proposal-data) (get oppose-votes proposal-data)))
            )
                (if (> total-votes u0)
                    (some (/ (* (get support-votes proposal-data) u100) total-votes))
                    (some u0)
                )
            )
        none
    )
)

