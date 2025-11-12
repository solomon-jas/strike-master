;; StrikeMaster: Decentralized Options Protocol
;;
;; A sophisticated financial derivatives platform enabling trustless options trading
;; with automated collateral management, premium calculations, and exercise mechanics.
;;
;; This protocol facilitates the creation, trading, and settlement of European-style
;; options contracts with integrated price oracle feeds and multi-token support.
;; Built for institutional-grade reliability with comprehensive risk management.

;; Define SIP-010 trait for token compatibility
(define-trait sip-010-trait (
  (transfer
    (uint principal principal (optional (buff 34)))
    (response bool uint)
  )
  (get-balance
    (principal)
    (response uint uint)
  )
  (get-total-supply
    ()
    (response uint uint)
  )
  (get-decimals
    ()
    (response uint uint)
  )
  (get-token-uri
    ()
    (response (optional (string-utf8 256)) uint)
  )
  (get-name
    ()
    (response (string-ascii 32) uint)
  )
  (get-symbol
    ()
    (response (string-ascii 32) uint)
  )
))

;; ERROR CONSTANTS

(define-constant ERR-NOT-AUTHORIZED (err u1000))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1001))
(define-constant ERR-INVALID-EXPIRY (err u1002))
(define-constant ERR-INVALID-STRIKE-PRICE (err u1003))
(define-constant ERR-OPTION-NOT-FOUND (err u1004))
(define-constant ERR-OPTION-EXPIRED (err u1005))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u1006))
(define-constant ERR-ALREADY-EXERCISED (err u1007))
(define-constant ERR-INVALID-PREMIUM (err u1008))
(define-constant ERR-INVALID-TOKEN (err u1009))
(define-constant ERR-INVALID-SYMBOL (err u1010))
(define-constant ERR-INVALID-TIMESTAMP (err u1011))
(define-constant ERR-INVALID-ADDRESS (err u1012))
(define-constant ERR-ZERO-ADDRESS (err u1013))
(define-constant ERR-EMPTY-SYMBOL (err u1014))

;; UTILITY FUNCTIONS

(define-private (get-min
    (a uint)
    (b uint)
  )
  (if (< a b)
    a
    b
  )
)

;; DATA STRUCTURES

;; Core options registry mapping option IDs to contract details
(define-map options
  uint
  {
    writer: principal,
    holder: (optional principal),
    collateral-amount: uint,
    strike-price: uint,
    premium: uint,
    expiry: uint,
    is-exercised: bool,
    option-type: (string-ascii 4), ;; "CALL" or "PUT"
    state: (string-ascii 9), ;; "ACTIVE", "EXPIRED", "EXERCISED"
  }
)

;; User portfolio tracking for positions and collateral management
(define-map user-positions
  principal
  {
    written-options: (list 10 uint),
    held-options: (list 10 uint),
    total-collateral-locked: uint,
  }
)

;; Token whitelist for approved collateral assets
(define-map approved-tokens
  principal
  bool
)

;; Price oracle data feeds for underlying assets
(define-map price-feeds
  (string-ascii 10)
  {
    price: uint,
    timestamp: uint,
    source: principal,
  }
)

;; Allowed trading symbols for price feed validation
(define-map allowed-symbols
  (string-ascii 10)
  bool
)

;; STATE VARIABLES

;; Unique identifier counter for new options contracts
(define-data-var next-option-id uint u1)

;; Protocol governance and fee structure
(define-data-var contract-owner principal tx-sender)
(define-data-var protocol-fee-rate uint u100) ;; 1% = 100 basis points

;; CORE TRADING FUNCTIONS

;; Creates a new options contract with specified parameters
;; Writer must provide adequate collateral based on option type and strike price
(define-public (write-option
    (token <sip-010-trait>)
    (collateral-amount uint)
    (strike-price uint)
    (premium uint)
    (expiry uint)
    (option-type (string-ascii 4))
  )
  (let (
      (option-id (var-get next-option-id))
      (current-time stacks-block-height)
      (token-principal (contract-of token))
    )
    ;; Comprehensive parameter validation
    (asserts! (is-approved-token token-principal) ERR-INVALID-TOKEN)
    (asserts! (> expiry current-time) ERR-INVALID-EXPIRY)
    (asserts! (> strike-price u0) ERR-INVALID-STRIKE-PRICE)
    (asserts! (> premium u0) ERR-INVALID-PREMIUM)
    (asserts!
      (check-collateral-requirement collateral-amount strike-price option-type)
      ERR-INSUFFICIENT-COLLATERAL
    )

    ;; Lock collateral tokens in contract escrow
    (try! (contract-call? token transfer collateral-amount tx-sender
      (as-contract tx-sender) none
    ))

    ;; Initialize new options contract
    (map-set options option-id {
      writer: tx-sender,
      holder: none,
      collateral-amount: collateral-amount,
      strike-price: strike-price,
      premium: premium,
      expiry: expiry,
      is-exercised: false,
      option-type: option-type,
      state: "ACTIVE",
    })

    ;; Update writer's position tracking
    (let ((current-position (default-to {
        written-options: (list),
        held-options: (list),
        total-collateral-locked: u0,
      }
        (map-get? user-positions tx-sender)
      )))
      (map-set user-positions tx-sender
        (merge current-position {
          written-options: (unwrap-panic (as-max-len? (append (get written-options current-position) option-id)
            u10
          )),
          total-collateral-locked: (+ (get total-collateral-locked current-position) collateral-amount),
        })
      )
    )

    ;; Increment global option counter
    (var-set next-option-id (+ option-id u1))
    (ok option-id)
  )
)

;; Purchases an existing options contract by paying the premium
;; Transfers ownership rights to the buyer for future exercise
(define-public (buy-option
    (token <sip-010-trait>)
    (option-id uint)
  )
  (let (
      (option (unwrap! (map-get? options option-id) ERR-OPTION-NOT-FOUND))
      (premium (get premium option))
      (token-principal (contract-of token))
    )
    ;; Validate transaction requirements
    (asserts! (is-approved-token token-principal) ERR-INVALID-TOKEN)
    (asserts! (is-none (get holder option)) ERR-ALREADY-EXERCISED)
    (asserts! (< stacks-block-height (get expiry option)) ERR-OPTION-EXPIRED)

    ;; Transfer premium payment to option writer
    (try! (contract-call? token transfer premium tx-sender (get writer option) none))

    ;; Transfer ownership to buyer
    (map-set options option-id (merge option { holder: (some tx-sender) }))

    ;; Update buyer's position tracking
    (let ((current-position (default-to {
        written-options: (list),
        held-options: (list),
        total-collateral-locked: u0,
      }
        (map-get? user-positions tx-sender)
      )))
      (map-set user-positions tx-sender
        (merge current-position { held-options: (unwrap-panic (as-max-len? (append (get held-options current-position) option-id) u10)) })
      )
    )

    (ok true)
  )
)

;; Executes an options contract at current market price
;; Calculates payout based on moneyness and settles with collateral
(define-public (exercise-option
    (token <sip-010-trait>)
    (option-id uint)
  )
  (let (
      (option (unwrap! (map-get? options option-id) ERR-OPTION-NOT-FOUND))
      (current-price (get-current-price))
      (token-principal (contract-of token))
    )
    ;; Validate exercise authority and contract state
    (asserts! (is-approved-token token-principal) ERR-INVALID-TOKEN)
    (asserts! (is-eq (some tx-sender) (get holder option)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-exercised option)) ERR-ALREADY-EXERCISED)
    (asserts! (< stacks-block-height (get expiry option)) ERR-OPTION-EXPIRED)

    ;; Route to appropriate exercise logic
    (if (is-eq (get option-type option) "CALL")
      (exercise-call token option current-price)
      (exercise-put token option current-price)
    )
  )
)

;; PRIVATE HELPER FUNCTIONS

;; Validates minimum collateral requirements based on option type
(define-private (check-collateral-requirement
    (amount uint)
    (strike uint)
    (option-type (string-ascii 4))
  )
  (if (is-eq option-type "CALL")
    (>= amount strike)
    (>= amount (/ (* strike u100000000) (get-current-price)))
  )
)

;; Handles call option exercise mechanics and payout calculation
(define-private (exercise-call
    (token <sip-010-trait>)
    (option {
      writer: principal,
      holder: (optional principal),
      collateral-amount: uint,
      strike-price: uint,
      premium: uint,
      expiry: uint,
      is-exercised: bool,
      option-type: (string-ascii 4),
      state: (string-ascii 9),
    })
    (current-price uint)
  )
  (let (
      (profit (- current-price (get strike-price option)))
      (payout (get-min profit (get collateral-amount option)))
    )
    ;; Distribute exercise payout to option holder
    (try! (as-contract (contract-call? token transfer payout tx-sender
    (unwrap! (get holder option) ERR-NOT-AUTHORIZED) none
    )))

    ;; Return remaining collateral to writer
    (try! (as-contract (contract-call? token transfer (- (get collateral-amount option) payout)
      tx-sender (get writer option) none
    )))

    ;; Mark contract as exercised
    (map-set options (get-option-id option)
      (merge option {
        is-exercised: true,
        state: "EXERCISED",
      })
    )

    (ok true)
  )
)

;; Handles put option exercise mechanics and payout calculation
(define-private (exercise-put
    (token <sip-010-trait>)
    (option {
      writer: principal,
      holder: (optional principal),
      collateral-amount: uint,
      strike-price: uint,
      premium: uint,
      expiry: uint,
      is-exercised: bool,
      option-type: (string-ascii 4),
      state: (string-ascii 9),
    })
    (current-price uint)
  )
  (let (
      (profit (- (get strike-price option) current-price))
      (payout (get-min profit (get collateral-amount option)))
    )
    ;; Distribute exercise payout to option holder
    (try! (as-contract (contract-call? token transfer payout tx-sender
      (unwrap! (get holder option) ERR-NOT-AUTHORIZED) none
    )))

    ;; Return remaining collateral to writer
    (try! (as-contract (contract-call? token transfer (- (get collateral-amount option) payout)
      tx-sender (get writer option) none
    )))

    ;; Mark contract as exercised
    (map-set options (get-option-id option)
      (merge option {
        is-exercised: true,
        state: "EXERCISED",
      })
    )

    (ok true)
  )
)

;; ORACLE AND VALIDATION UTILITIES

;; Retrieves current market price from oracle feeds
(define-private (get-current-price)
  (get price (unwrap! (map-get? price-feeds "BTC-USD") u0))
)

;; Helper function to extract option ID from contract structure
(define-private (get-option-id (option {
  writer: principal,
  holder: (optional principal),
  collateral-amount: uint,
  strike-price: uint,
  premium: uint,
  expiry: uint,
  is-exercised: bool,
  option-type: (string-ascii 4),
  state: (string-ascii 9),
}))
  (var-get next-option-id)
)

;; Validates token approval status for trading operations
(define-private (is-approved-token (token principal))
  (default-to false (map-get? approved-tokens token))
)

;; Validates symbol authorization for price feed operations
(define-private (is-allowed-symbol (symbol (string-ascii 10)))
  (default-to false (map-get? allowed-symbols symbol))
)

;; Comprehensive principal address validation
(define-private (is-valid-principal (address principal))
  (and
    (not (is-eq address (as-contract tx-sender))) ;; Exclude contract address
    (not (is-eq address .base)) ;; Exclude base contract
    (not (is-eq address tx-sender)) ;; Exclude owner self-reference
    true
  )
)

;; Trading symbol format validation
(define-private (is-valid-symbol (symbol (string-ascii 10)))
  (and
    (not (is-eq symbol "")) ;; Non-empty requirement
    (not (is-eq symbol " ")) ;; No whitespace-only symbols
    (>= (len symbol) u2) ;; Minimum length enforcement
  )
)

;; Critical token protection (prevents removal of essential assets)
(define-private (is-critical-token (token principal))
  (or
    (is-eq token .wrapped-btc)
    (is-eq token .wrapped-stx)
  )
)

;; Critical symbol protection (prevents removal of essential price feeds)
(define-private (is-critical-symbol (symbol (string-ascii 10)))
  (or
    (is-eq symbol "BTC-USD")
    (is-eq symbol "STX-USD")
  )
)

;; READ-ONLY QUERY FUNCTIONS

;; Retrieves complete option contract details by ID
(define-read-only (get-option (option-id uint))
  (map-get? options option-id)
)

;; Fetches user's complete trading position and collateral status
(define-read-only (get-user-position (user principal))
  (map-get? user-positions user)
)

;; Returns current protocol fee rate in basis points
(define-read-only (get-protocol-fee-rate)
  (var-get protocol-fee-rate)
)

;; ADMINISTRATIVE FUNCTIONS

;; Updates protocol fee structure (owner-only operation)
(define-public (set-protocol-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-rate u1000) ERR-INVALID-PREMIUM) ;; Maximum 10% fee cap
    (var-set protocol-fee-rate new-rate)
    (ok true)
  )
)

;; Updates oracle price feeds with current market data
(define-public (update-price-feed
    (symbol (string-ascii 10))
    (price uint)
    (timestamp uint)
  )
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (is-allowed-symbol symbol) ERR-INVALID-SYMBOL)
    (asserts! (>= timestamp stacks-block-height) ERR-INVALID-TIMESTAMP)
    (asserts! (> price u0) ERR-INVALID-STRIKE-PRICE)

    (map-set price-feeds symbol {
      price: price,
      timestamp: timestamp,
      source: tx-sender,
    })
    (ok true)
  )
)

;; Manages token whitelist for approved collateral assets
(define-public (set-approved-token
    (token principal)
    (approved bool)
  )
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal token) ERR-INVALID-ADDRESS)
    (asserts! (not (is-eq token .base)) ERR-INVALID-TOKEN)

    ;; Protect critical tokens from unauthorized removal
    (asserts! (or
      approved
      (not (is-critical-token token))
    )
      ERR-NOT-AUTHORIZED
    )

    (map-set approved-tokens token approved)
    (ok true)
  )
)

;; Manages allowed trading symbols for price feed operations
(define-public (set-allowed-symbol
    (symbol (string-ascii 10))
    (allowed bool)
  )
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-symbol symbol) ERR-EMPTY-SYMBOL)

    ;; Protect critical symbols from unauthorized removal
    (asserts! (or
      allowed
      (not (is-critical-symbol symbol))
    )
      ERR-NOT-AUTHORIZED
    )

    (map-set allowed-symbols symbol allowed)
    (ok true)
  )
)