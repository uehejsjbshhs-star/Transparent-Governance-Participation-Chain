;; representative-accountability-monitor
;; Automated tracking of elected officials' voting records and campaign promise fulfillment
;; Generates transparency reports and performance metrics for public oversight

;; Constants
(define-constant contract-owner tx-sender)
(define-constant max-promise-length u1000)
(define-constant max-report-length u2000)
(define-constant max-representatives u500)
(define-constant blocks-per-quarter u12960) ;; ~90 days
(define-constant blocks-per-year u51840) ;; ~360 days

;; Error codes
(define-constant err-not-found (err u400))
(define-constant err-unauthorized (err u401))
(define-constant err-invalid-input (err u402))
(define-constant err-already-exists (err u403))
(define-constant err-invalid-status (err u404))
(define-constant err-invalid-period (err u405))
(define-constant err-representative-inactive (err u406))
(define-constant err-insufficient-evidence (err u407))
(define-constant err-duplicate-vote (err u408))
(define-constant err-evaluation-locked (err u409))

;; Representative status types
(define-constant status-active u0)
(define-constant status-suspended u1)
(define-constant status-inactive u2)
(define-constant status-terminated u3)

;; Promise status types
(define-constant promise-pending u0)
(define-constant promise-in-progress u1)
(define-constant promise-fulfilled u2)
(define-constant promise-broken u3)
(define-constant promise-partially-fulfilled u4)

;; Vote alignment types
(define-constant vote-aligned u0)
(define-constant vote-opposite u1)
(define-constant vote-abstained u2)
(define-constant vote-absent u3)

;; Data Variables
(define-data-var accountability-admin principal contract-owner)
(define-data-var next-representative-id uint u1)
(define-data-var next-promise-id uint u1)
(define-data-var next-report-id uint u1)
(define-data-var current-term-start uint stacks-stacks-block-height)
(define-data-var evaluation-period-active bool false)

;; Representative profiles with comprehensive tracking
(define-map representatives
    { representative-id: uint }
    {
        name: (string-ascii 100),
        office: (string-ascii 100),
        constituency: (string-ascii 100),
        party-affiliation: (string-ascii 50),
        term-start: uint,
        term-end: uint,
        status: uint,
        total-votes: uint,
        votes-aligned: uint,
        votes-opposite: uint,
        votes-abstained: uint,
        votes-absent: uint,
        promises-made: uint,
        promises-fulfilled: uint,
        promises-broken: uint,
        transparency-score: uint,
        public-trust-rating: uint,
        last-evaluation: uint,
        contact-info: (string-ascii 200),
        verified-by: principal
    }
)

;; Campaign promises and their tracking
(define-map campaign-promises
    { promise-id: uint }
    {
        representative-id: uint,
        promise-text: (string-ascii 1000),
        category: (string-ascii 50),
        priority-level: uint, ;; 1-5 scale
        deadline: uint,
        status: uint,
        progress-percentage: uint,
        evidence-links: (string-ascii 500),
        citizen-evaluations: uint,
        fulfillment-date: uint,
        impact-score: uint,
        created-at: uint,
        last-updated: uint,
        updated-by: principal
    }
)

;; Legislative voting records
(define-map voting-records
    { representative-id: uint, bill-id: uint }
    {
        bill-title: (string-ascii 200),
        vote-cast: uint, ;; aligned, opposite, abstained, absent
        vote-date: uint,
        promise-alignment: bool, ;; Does this vote align with promises?
        constituency-support: uint, ;; Percentage of constituency support
        justification: (string-ascii 500),
        impact-assessment: (string-ascii 300),
        recorded-by: principal
    }
)

;; Quarterly performance reports
(define-map performance-reports
    { report-id: uint }
    {
        representative-id: uint,
        reporting-period-start: uint,
        reporting-period-end: uint,
        promises-progress: (string-ascii 1000),
        key-achievements: (string-ascii 1000),
        challenges-faced: (string-ascii 1000),
        upcoming-priorities: (string-ascii 1000),
        transparency-score: uint,
        citizen-satisfaction: uint,
        overall-rating: uint,
        generated-at: uint,
        verified: bool,
        verifier: principal
    }
)

;; Citizen evaluations of representatives
(define-map citizen-evaluations
    { representative-id: uint, evaluator: principal, period: uint }
    {
        overall-rating: uint, ;; 1-10 scale
        promise-keeping: uint,
        responsiveness: uint,
        transparency: uint,
        effectiveness: uint,
        comments: (string-ascii 500),
        evidence-provided: (string-ascii 300),
        evaluation-date: uint,
        verified-citizen: bool
    }
)

;; Public trust metrics aggregation
(define-map trust-metrics
    { representative-id: uint, metric-period: uint }
    {
        total-evaluations: uint,
        average-rating: uint,
        promise-fulfillment-rate: uint,
        vote-alignment-rate: uint,
        responsiveness-score: uint,
        transparency-index: uint,
        public-support-level: uint,
        controversy-index: uint,
        last-calculated: uint
    }
)

;; Accountability alerts for significant events
(define-map accountability-alerts
    { alert-id: uint }
    {
        representative-id: uint,
        alert-type: (string-ascii 50), ;; "promise-broken", "vote-misalignment", "transparency-drop"
        severity: uint, ;; 1-5 scale
        description: (string-ascii 500),
        evidence: (string-ascii 500),
        created-at: uint,
        acknowledged: bool,
        response-provided: bool,
        response-text: (string-ascii 1000),
        created-by: principal
    }
)

;; Public Functions

;; Register a new representative for monitoring
(define-public (register-representative
    (name (string-ascii 100))
    (office (string-ascii 100))
    (constituency (string-ascii 100))
    (party-affiliation (string-ascii 50))
    (term-duration uint)
    (contact-info (string-ascii 200))
    )
    (let (
        (representative-id (var-get next-representative-id))
        (term-end (+ stacks-block-height term-duration))
    )
        (asserts! (is-eq tx-sender (var-get accountability-admin)) err-unauthorized)
        (asserts! (and (> (len name) u0) (> (len office) u0)) err-invalid-input)
        (asserts! (> term-duration blocks-per-quarter) err-invalid-period)
        
        (map-set representatives
            { representative-id: representative-id }
            {
                name: name,
                office: office,
                constituency: constituency,
                party-affiliation: party-affiliation,
                term-start: stacks-block-height,
                term-end: term-end,
                status: status-active,
                total-votes: u0,
                votes-aligned: u0,
                votes-opposite: u0,
                votes-abstained: u0,
                votes-absent: u0,
                promises-made: u0,
                promises-fulfilled: u0,
                promises-broken: u0,
                transparency-score: u50, ;; Starting score
                public-trust-rating: u50,
                last-evaluation: stacks-block-height,
                contact-info: contact-info,
                verified-by: tx-sender
            }
        )
        
        (var-set next-representative-id (+ representative-id u1))
        (ok representative-id)
    )
)

;; Record a campaign promise
(define-public (record-campaign-promise
    (representative-id uint)
    (promise-text (string-ascii 1000))
    (category (string-ascii 50))
    (priority-level uint)
    (deadline uint)
    )
    (let (
        (promise-id (var-get next-promise-id))
        (representative-data (unwrap! (map-get? representatives { representative-id: representative-id }) err-not-found))
    )
        (asserts! (is-eq (get status representative-data) status-active) err-representative-inactive)
        (asserts! (and (> (len promise-text) u0) (<= (len promise-text) max-promise-length)) err-invalid-input)
        (asserts! (and (>= priority-level u1) (<= priority-level u5)) err-invalid-input)
        (asserts! (> deadline stacks-block-height) err-invalid-period)
        
        (map-set campaign-promises
            { promise-id: promise-id }
            {
                representative-id: representative-id,
                promise-text: promise-text,
                category: category,
                priority-level: priority-level,
                deadline: deadline,
                status: promise-pending,
                progress-percentage: u0,
                evidence-links: "",
                citizen-evaluations: u0,
                fulfillment-date: u0,
                impact-score: u0,
                created-at: stacks-block-height,
                last-updated: stacks-block-height,
                updated-by: tx-sender
            }
        )
        
        ;; Update representative promise count
        (map-set representatives
            { representative-id: representative-id }
            (merge representative-data {
                promises-made: (+ (get promises-made representative-data) u1)
            })
        )
        
        (var-set next-promise-id (+ promise-id u1))
        (ok promise-id)
    )
)

;; Record a legislative vote
(define-public (record-vote
    (representative-id uint)
    (bill-id uint)
    (bill-title (string-ascii 200))
    (vote-cast uint)
    (promise-alignment bool)
    (constituency-support uint)
    (justification (string-ascii 500))
    )
    (let (
        (representative-data (unwrap! (map-get? representatives { representative-id: representative-id }) err-not-found))
        (existing-vote (map-get? voting-records { representative-id: representative-id, bill-id: bill-id }))
    )
        (asserts! (is-none existing-vote) err-duplicate-vote)
        (asserts! (is-eq (get status representative-data) status-active) err-representative-inactive)
        (asserts! (<= vote-cast vote-absent) err-invalid-input)
        (asserts! (<= constituency-support u100) err-invalid-input)
        
        ;; Record the vote
        (map-set voting-records
            { representative-id: representative-id, bill-id: bill-id }
            {
                bill-title: bill-title,
                vote-cast: vote-cast,
                vote-date: stacks-block-height,
                promise-alignment: promise-alignment,
                constituency-support: constituency-support,
                justification: justification,
                impact-assessment: "",
                recorded-by: tx-sender
            }
        )
        
        ;; Update representative voting statistics
        (let (
            (updated-stats
                (merge representative-data {
                    total-votes: (+ (get total-votes representative-data) u1),
                    votes-aligned: (if (is-eq vote-cast vote-aligned)
                                     (+ (get votes-aligned representative-data) u1)
                                     (get votes-aligned representative-data)),
                    votes-opposite: (if (is-eq vote-cast vote-opposite)
                                      (+ (get votes-opposite representative-data) u1)
                                      (get votes-opposite representative-data)),
                    votes-abstained: (if (is-eq vote-cast vote-abstained)
                                       (+ (get votes-abstained representative-data) u1)
                                       (get votes-abstained representative-data)),
                    votes-absent: (if (is-eq vote-cast vote-absent)
                                    (+ (get votes-absent representative-data) u1)
                                    (get votes-absent representative-data))
                })
            )
        )
            (map-set representatives { representative-id: representative-id } updated-stats)
        )
        
        (ok true)
    )
)

;; Update promise status and progress
(define-public (update-promise-status
    (promise-id uint)
    (new-status uint)
    (progress-percentage uint)
    (evidence-links (string-ascii 500))
    (impact-score uint)
    )
    (let (
        (promise-data (unwrap! (map-get? campaign-promises { promise-id: promise-id }) err-not-found))
        (representative-data (unwrap! (map-get? representatives { representative-id: (get representative-id promise-data) }) err-not-found))
    )
        (asserts! (<= new-status promise-partially-fulfilled) err-invalid-status)
        (asserts! (<= progress-percentage u100) err-invalid-input)
        (asserts! (<= impact-score u100) err-invalid-input)
        
        ;; Update promise record
        (map-set campaign-promises
            { promise-id: promise-id }
            (merge promise-data {
                status: new-status,
                progress-percentage: progress-percentage,
                evidence-links: evidence-links,
                fulfillment-date: (if (is-eq new-status promise-fulfilled) stacks-block-height u0),
                impact-score: impact-score,
                last-updated: stacks-block-height,
                updated-by: tx-sender
            })
        )
        
        ;; Update representative statistics
        (let (
            (old-status (get status promise-data))
            (fulfilled-change (if (and (not (is-eq old-status promise-fulfilled)) (is-eq new-status promise-fulfilled)) u1 u0))
            (broken-change (if (and (not (is-eq old-status promise-broken)) (is-eq new-status promise-broken)) u1 u0))
        )
            (map-set representatives
                { representative-id: (get representative-id promise-data) }
                (merge representative-data {
                    promises-fulfilled: (+ (get promises-fulfilled representative-data) fulfilled-change),
                    promises-broken: (+ (get promises-broken representative-data) broken-change)
                })
            )
        )
        
        (ok true)
    )
)

;; Submit citizen evaluation
(define-public (submit-citizen-evaluation
    (representative-id uint)
    (overall-rating uint)
    (promise-keeping uint)
    (responsiveness uint)
    (transparency uint)
    (effectiveness uint)
    (comments (string-ascii 500))
    )
    (let (
        (representative-data (unwrap! (map-get? representatives { representative-id: representative-id }) err-not-found))
        (current-period (/ (- stacks-block-height (get term-start representative-data)) blocks-per-quarter))
        (existing-evaluation (map-get? citizen-evaluations { representative-id: representative-id, evaluator: tx-sender, period: current-period }))
    )
        (asserts! (is-none existing-evaluation) err-already-exists)
        (asserts! (is-eq (get status representative-data) status-active) err-representative-inactive)
        (asserts! (and (<= overall-rating u10) (>= overall-rating u1)) err-invalid-input)
        (asserts! (and (<= promise-keeping u10) (>= promise-keeping u1)) err-invalid-input)
        (asserts! (and (<= responsiveness u10) (>= responsiveness u1)) err-invalid-input)
        (asserts! (and (<= transparency u10) (>= transparency u1)) err-invalid-input)
        (asserts! (and (<= effectiveness u10) (>= effectiveness u1)) err-invalid-input)
        
        (map-set citizen-evaluations
            { representative-id: representative-id, evaluator: tx-sender, period: current-period }
            {
                overall-rating: overall-rating,
                promise-keeping: promise-keeping,
                responsiveness: responsiveness,
                transparency: transparency,
                effectiveness: effectiveness,
                comments: comments,
                evidence-provided: "",
                evaluation-date: stacks-block-height,
                verified-citizen: true
            }
        )
        
        (ok true)
    )
)

;; Generate performance report
(define-public (generate-performance-report
    (representative-id uint)
    (promises-progress (string-ascii 1000))
    (key-achievements (string-ascii 1000))
    (challenges-faced (string-ascii 1000))
    (upcoming-priorities (string-ascii 1000))
    )
    (let (
        (representative-data (unwrap! (map-get? representatives { representative-id: representative-id }) err-not-found))
        (report-id (var-get next-report-id))
        (current-quarter-start (- stacks-block-height blocks-per-quarter))
        (transparency-score (calculate-transparency-score representative-id))
    )
        (asserts! (is-eq (get status representative-data) status-active) err-representative-inactive)
        
        (map-set performance-reports
            { report-id: report-id }
            {
                representative-id: representative-id,
                reporting-period-start: current-quarter-start,
                reporting-period-end: stacks-block-height,
                promises-progress: promises-progress,
                key-achievements: key-achievements,
                challenges-faced: challenges-faced,
                upcoming-priorities: upcoming-priorities,
                transparency-score: transparency-score,
                citizen-satisfaction: (calculate-citizen-satisfaction representative-id),
                overall-rating: (calculate-overall-rating representative-id),
                generated-at: stacks-block-height,
                verified: false,
                verifier: (var-get accountability-admin)
            }
        )
        
        (var-set next-report-id (+ report-id u1))
        (ok report-id)
    )
)

;; Administrative functions
(define-public (create-accountability-alert
    (representative-id uint)
    (alert-type (string-ascii 50))
    (severity uint)
    (description (string-ascii 500))
    (evidence (string-ascii 500))
    )
    (let (
        (representative-data (unwrap! (map-get? representatives { representative-id: representative-id }) err-not-found))
    )
        (asserts! (and (>= severity u1) (<= severity u5)) err-invalid-input)
        (asserts! (> (len description) u0) err-invalid-input)
        
        (map-set accountability-alerts
            { alert-id: (var-get next-report-id) }
            {
                representative-id: representative-id,
                alert-type: alert-type,
                severity: severity,
                description: description,
                evidence: evidence,
                created-at: stacks-block-height,
                acknowledged: false,
                response-provided: false,
                response-text: "",
                created-by: tx-sender
            }
        )
        
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-representative-info (representative-id uint))
    (map-get? representatives { representative-id: representative-id })
)

(define-read-only (get-campaign-promise (promise-id uint))
    (map-get? campaign-promises { promise-id: promise-id })
)

(define-read-only (get-voting-record (representative-id uint) (bill-id uint))
    (map-get? voting-records { representative-id: representative-id, bill-id: bill-id })
)

(define-read-only (get-performance-report (report-id uint))
    (map-get? performance-reports { report-id: report-id })
)

(define-read-only (get-citizen-evaluation (representative-id uint) (evaluator principal) (period uint))
    (map-get? citizen-evaluations { representative-id: representative-id, evaluator: evaluator, period: period })
)

(define-read-only (get-trust-metrics (representative-id uint) (metric-period uint))
    (map-get? trust-metrics { representative-id: representative-id, metric-period: metric-period })
)

;; Private helper functions

(define-private (calculate-transparency-score (representative-id uint))
    (let (
        (representative-data (unwrap-panic (map-get? representatives { representative-id: representative-id })))
        (promise-fulfillment-rate (if (> (get promises-made representative-data) u0)
                                    (/ (* (get promises-fulfilled representative-data) u100) (get promises-made representative-data))
                                    u50))
        (vote-alignment-rate (if (> (get total-votes representative-data) u0)
                               (/ (* (get votes-aligned representative-data) u100) (get total-votes representative-data))
                               u50))
    )
        (/ (+ promise-fulfillment-rate vote-alignment-rate) u2)
    )
)

(define-private (calculate-citizen-satisfaction (representative-id uint))
    ;; Placeholder - would aggregate recent citizen evaluations
    u50
)

(define-private (calculate-overall-rating (representative-id uint))
    (let (
        (transparency (calculate-transparency-score representative-id))
        (satisfaction (calculate-citizen-satisfaction representative-id))
    )
        (/ (+ transparency satisfaction) u2)
    )
)

