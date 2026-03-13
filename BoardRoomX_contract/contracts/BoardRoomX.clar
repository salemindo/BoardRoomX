;; title: BoardRoomX
;; version: 1.0.0
;; summary: On-chain C-suite appointment and strategic mandate governance
;; description: BoardRoomX provides transparent on-chain mechanics for
;;   C-suite appointments and strategic-direction mandates. Board members
;;   propose, vote on, and ratify executive appointments and strategic
;;   initiatives with full auditability.

;; =====================================================================
;; CONSTANTS
;; =====================================================================

;; Contract deployer is the initial board chairperson
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_ALREADY_BOARD_MEMBER (err u101))
(define-constant ERR_NOT_BOARD_MEMBER (err u102))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u103))
(define-constant ERR_PROPOSAL_EXPIRED (err u104))
(define-constant ERR_PROPOSAL_STILL_ACTIVE (err u105))
(define-constant ERR_ALREADY_VOTED (err u106))
(define-constant ERR_INVALID_ROLE (err u107))
(define-constant ERR_ROLE_OCCUPIED (err u108))
(define-constant ERR_ROLE_NOT_OCCUPIED (err u109))
(define-constant ERR_PROPOSAL_ALREADY_EXECUTED (err u110))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u111))
(define-constant ERR_INVALID_INPUT (err u112))
(define-constant ERR_CANNOT_REMOVE_SELF (err u113))

;; Proposal types
(define-constant PROPOSAL_TYPE_APPOINTMENT u1)
(define-constant PROPOSAL_TYPE_REMOVAL u2)
(define-constant PROPOSAL_TYPE_MANDATE u3)

;; Proposal status
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PASSED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_EXECUTED u4)

;; Voting duration in blocks (~24 hours at ~10 min/block = 144 blocks)
(define-constant VOTING_DURATION u144)

;; Recognized C-suite role identifiers
(define-constant ROLE_CEO u1)
(define-constant ROLE_CFO u2)
(define-constant ROLE_CTO u3)
(define-constant ROLE_COO u4)
(define-constant ROLE_CMO u5)

;; =====================================================================
;; DATA VARIABLES
;; =====================================================================

;; Auto-incrementing proposal counter
(define-data-var proposal-counter uint u0)

;; Total number of board members (used for quorum calculations)
(define-data-var board-member-count uint u0)

;; Quorum percentage required to pass a proposal (50 = 50%)
(define-data-var quorum-percentage uint u50)

;; =====================================================================
;; DATA MAPS
;; =====================================================================

;; Board membership registry
(define-map board-members
  principal
  {
    added-at: uint,      ;; block height when added
    active: bool         ;; whether currently active
  }
)

;; Proposal storage
(define-map proposals
  uint  ;; proposal-id
  {
    proposer: principal,
    proposal-type: uint,         ;; 1=appointment, 2=removal, 3=mandate
    title: (string-ascii 80),
    description: (string-ascii 256),
    role-id: uint,               ;; C-suite role (0 if mandate type)
    nominee: (optional principal),;; nominee for appointment/removal
    created-at: uint,            ;; block height
    expires-at: uint,            ;; block height
    votes-for: uint,
    votes-against: uint,
    status: uint,
    executed: bool
  }
)

;; Track individual votes per proposal
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool }  ;; true = for, false = against
)

;; Map role-id -> current occupant
(define-map csuite-roles
  uint  ;; role-id
  {
    occupant: principal,
    appointed-at: uint,       ;; block height
    appointed-via: uint       ;; proposal-id
  }
)

;; Executed strategic mandates log
(define-map mandates
  uint  ;; proposal-id used as mandate-id
  {
    title: (string-ascii 80),
    description: (string-ascii 256),
    enacted-at: uint
  }
)

;; =====================================================================
;; PRIVATE FUNCTIONS
;; =====================================================================

;; Check if caller is a board member
(define-private (is-board-member (who principal))
  (match (map-get? board-members who)
    member (get active member)
    false
  )
)

;; Validate a role-id is within the recognized set
(define-private (is-valid-role (role-id uint))
  (and (>= role-id ROLE_CEO) (<= role-id ROLE_CMO))
)

;; Check whether a proposal has reached quorum and passed
(define-private (has-quorum-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    prop
      (let
        (
          (total-votes (+ (get votes-for prop) (get votes-against prop)))
          (member-count (var-get board-member-count))
          (quorum-needed (/ (* member-count (var-get quorum-percentage)) u100))
        )
        (and
          (>= total-votes (if (> quorum-needed u0) quorum-needed u1))
          (> (get votes-for prop) (get votes-against prop))
        )
      )
    false
  )
)

;; =====================================================================
;; PUBLIC FUNCTIONS - Board Management
;; =====================================================================

;; Initialize: add deployer as first board member
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? board-members CONTRACT_OWNER)) ERR_ALREADY_BOARD_MEMBER)
    (map-set board-members CONTRACT_OWNER { added-at: stacks-block-height, active: true })
    (var-set board-member-count u1)
    (ok true)
  )
)

;; Add a new board member (only existing board members can add)
(define-public (add-board-member (new-member principal))
  (begin
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (asserts! (not (is-board-member new-member)) ERR_ALREADY_BOARD_MEMBER)
    (map-set board-members new-member { added-at: stacks-block-height, active: true })
    (var-set board-member-count (+ (var-get board-member-count) u1))
    (ok true)
  )
)

;; Remove a board member (only contract owner)
(define-public (remove-board-member (member principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-board-member member) ERR_NOT_BOARD_MEMBER)
    (asserts! (not (is-eq member CONTRACT_OWNER)) ERR_CANNOT_REMOVE_SELF)
    (map-set board-members member { added-at: stacks-block-height, active: false })
    (var-set board-member-count (- (var-get board-member-count) u1))
    (ok true)
  )
)

;; =====================================================================
;; PUBLIC FUNCTIONS - Proposal Creation
;; =====================================================================

;; Propose a C-suite appointment
(define-public (propose-appointment
    (title (string-ascii 80))
    (description (string-ascii 256))
    (role-id uint)
    (nominee principal)
  )
  (let
    (
      (pid (+ (var-get proposal-counter) u1))
    )
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (asserts! (is-valid-role role-id) ERR_INVALID_ROLE)
    (asserts! (is-none (map-get? csuite-roles role-id)) ERR_ROLE_OCCUPIED)
    (map-set proposals pid {
      proposer: tx-sender,
      proposal-type: PROPOSAL_TYPE_APPOINTMENT,
      title: title,
      description: description,
      role-id: role-id,
      nominee: (some nominee),
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height VOTING_DURATION),
      votes-for: u0,
      votes-against: u0,
      status: STATUS_ACTIVE,
      executed: false
    })
    (var-set proposal-counter pid)
    (ok pid)
  )
)

;; Propose removal of a C-suite executive
(define-public (propose-removal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (role-id uint)
  )
  (let
    (
      (pid (+ (var-get proposal-counter) u1))
    )
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (asserts! (is-valid-role role-id) ERR_INVALID_ROLE)
    (asserts! (is-some (map-get? csuite-roles role-id)) ERR_ROLE_NOT_OCCUPIED)
    (let
      (
        (current-exec (unwrap-panic (map-get? csuite-roles role-id)))
      )
      (map-set proposals pid {
        proposer: tx-sender,
        proposal-type: PROPOSAL_TYPE_REMOVAL,
        title: title,
        description: description,
        role-id: role-id,
        nominee: (some (get occupant current-exec)),
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height VOTING_DURATION),
        votes-for: u0,
        votes-against: u0,
        status: STATUS_ACTIVE,
        executed: false
      })
      (var-set proposal-counter pid)
      (ok pid)
    )
  )
)

;; Propose a strategic mandate (no specific role/nominee)
(define-public (propose-mandate
    (title (string-ascii 80))
    (description (string-ascii 256))
  )
  (let
    (
      (pid (+ (var-get proposal-counter) u1))
    )
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (map-set proposals pid {
      proposer: tx-sender,
      proposal-type: PROPOSAL_TYPE_MANDATE,
      title: title,
      description: description,
      role-id: u0,
      nominee: none,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height VOTING_DURATION),
      votes-for: u0,
      votes-against: u0,
      status: STATUS_ACTIVE,
      executed: false
    })
    (var-set proposal-counter pid)
    (ok pid)
  )
)

;; =====================================================================
;; PUBLIC FUNCTIONS - Voting
;; =====================================================================

;; Cast a vote on an active proposal
(define-public (vote (proposal-id uint) (vote-for bool))
  (let
    (
      (prop (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (asserts! (is-eq (get status prop) STATUS_ACTIVE) ERR_PROPOSAL_EXPIRED)
    (asserts! (<= stacks-block-height (get expires-at prop)) ERR_PROPOSAL_EXPIRED)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender }))
              ERR_ALREADY_VOTED)
    ;; Record the vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote-for }
    )
    ;; Update tally
    (if vote-for
      (map-set proposals proposal-id
        (merge prop { votes-for: (+ (get votes-for prop) u1) })
      )
      (map-set proposals proposal-id
        (merge prop { votes-against: (+ (get votes-against prop) u1) })
      )
    )
    (ok true)
  )
)

;; =====================================================================
;; PUBLIC FUNCTIONS - Proposal Finalization & Execution
;; =====================================================================

;; Finalize a proposal after voting period ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (prop (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-eq (get status prop) STATUS_ACTIVE) ERR_PROPOSAL_ALREADY_EXECUTED)
    (asserts! (> stacks-block-height (get expires-at prop)) ERR_PROPOSAL_STILL_ACTIVE)
    (if (has-quorum-passed proposal-id)
      (begin
        (map-set proposals proposal-id (merge prop { status: STATUS_PASSED }))
        (ok STATUS_PASSED)
      )
      (begin
        (map-set proposals proposal-id (merge prop { status: STATUS_REJECTED }))
        (ok STATUS_REJECTED)
      )
    )
  )
)

;; Execute a passed proposal (apply its effect on-chain)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (prop (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-board-member tx-sender) ERR_NOT_BOARD_MEMBER)
    (asserts! (is-eq (get status prop) STATUS_PASSED) ERR_PROPOSAL_NOT_PASSED)
    (asserts! (not (get executed prop)) ERR_PROPOSAL_ALREADY_EXECUTED)
    ;; Branch on proposal type
    (if (is-eq (get proposal-type prop) PROPOSAL_TYPE_APPOINTMENT)
      (begin
        ;; Appoint nominee to role
        (map-set csuite-roles (get role-id prop) {
          occupant: (unwrap-panic (get nominee prop)),
          appointed-at: stacks-block-height,
          appointed-via: proposal-id
        })
        (map-set proposals proposal-id (merge prop { executed: true, status: STATUS_EXECUTED }))
        (ok true)
      )
      (if (is-eq (get proposal-type prop) PROPOSAL_TYPE_REMOVAL)
        (begin
          ;; Remove executive from role
          (map-delete csuite-roles (get role-id prop))
          (map-set proposals proposal-id (merge prop { executed: true, status: STATUS_EXECUTED }))
          (ok true)
        )
        (begin
          ;; Record strategic mandate
          (map-set mandates proposal-id {
            title: (get title prop),
            description: (get description prop),
            enacted-at: stacks-block-height
          })
          (map-set proposals proposal-id (merge prop { executed: true, status: STATUS_EXECUTED }))
          (ok true)
        )
      )
    )
  )
)

;; =====================================================================
;; READ-ONLY FUNCTIONS
;; =====================================================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get current proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Check if a principal is an active board member
(define-read-only (get-board-member (who principal))
  (map-get? board-members who)
)

;; Get total board member count
(define-read-only (get-board-member-count)
  (var-get board-member-count)
)

;; Get current occupant of a C-suite role
(define-read-only (get-csuite-role (role-id uint))
  (map-get? csuite-roles role-id)
)

;; Get a voter's vote on a specific proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Check if an address has voted on a proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? proposal-votes { proposal-id: proposal-id, voter: voter }))
)

;; Get enacted mandate details
(define-read-only (get-mandate (mandate-id uint))
  (map-get? mandates mandate-id)
)

;; Get the current quorum percentage
(define-read-only (get-quorum-percentage)
  (var-get quorum-percentage)
)

;; Look up a role name by ID (convenience helper)
(define-read-only (get-role-name (role-id uint))
  (if (is-eq role-id ROLE_CEO) (ok "CEO")
    (if (is-eq role-id ROLE_CFO) (ok "CFO")
      (if (is-eq role-id ROLE_CTO) (ok "CTO")
        (if (is-eq role-id ROLE_COO) (ok "COO")
          (if (is-eq role-id ROLE_CMO) (ok "CMO")
            ERR_INVALID_ROLE
          )
        )
      )
    )
  )
)
