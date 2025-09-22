
;; title: CrossChainStable
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool for Bitcoin-backed stablecoins on Stacks
;; description: An automated market maker that enables trading between different Bitcoin-backed stablecoins
;; with constant product formula (x * y = k) for price discovery and liquidity provision.

;; traits
(use-trait sip-010-trait .sip-010-trait.sip-010-trait)

;; token definitions
;; Define the LP (Liquidity Provider) token that represents pool shares
(define-fungible-token lp-token)

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_INSUFFICIENT_LIQUIDITY (err u403))
(define-constant ERR_SLIPPAGE_TOO_HIGH (err u404))
(define-constant ERR_ZERO_AMOUNT (err u405))
(define-constant ERR_INVALID_TOKEN (err u406))
(define-constant ERR_POOL_NOT_INITIALIZED (err u407))
(define-constant ERR_POOL_ALREADY_INITIALIZED (err u408))
(define-constant ERR_MINIMUM_LIQUIDITY (err u409))

;; Fee constants (in basis points, 30 = 0.3%)
(define-constant TRADING_FEE u30)
(define-constant FEE_DENOMINATOR u10000)
(define-constant MINIMUM_LIQUIDITY u1000)

;; data vars
(define-data-var contract-enabled bool true)
(define-data-var total-lp-supply uint u0)

;; Pool state variables
(define-data-var token-a-reserve uint u0)
(define-data-var token-b-reserve uint u0)
(define-data-var pool-initialized bool false)

;; Fee collection
(define-data-var collected-fees-a uint u0)
(define-data-var collected-fees-b uint u0)

;; data maps
;; Track LP token balances for each user
(define-map lp-balances principal uint)

;; Track token addresses for the pool
(define-map pool-tokens {token-id: uint} principal)

;; Emergency pause functionality
(define-map emergency-paused {feature: (string-ascii 32)} bool)

;; public functions

;; Initialize the liquidity pool with two tokens
(define-public (initialize-pool (token-a-contract <sip-010-trait>)
                               (token-b-contract <sip-010-trait>)
                               (initial-a uint)
                               (initial-b uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (var-get pool-initialized)) ERR_POOL_ALREADY_INITIALIZED)
    (asserts! (and (> initial-a u0) (> initial-b u0)) ERR_ZERO_AMOUNT)

    ;; Store token contracts
    (map-set pool-tokens {token-id: u0} (contract-of token-a-contract))
    (map-set pool-tokens {token-id: u1} (contract-of token-b-contract))

    ;; Transfer initial liquidity from sender
    (try! (contract-call? token-a-contract transfer initial-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? token-b-contract transfer initial-b tx-sender (as-contract tx-sender) none))

    ;; Calculate initial LP tokens (geometric mean)
    (let ((initial-lp-tokens (sqrti (* initial-a initial-b))))
      ;; Mint LP tokens to sender (minus minimum liquidity)
      (try! (ft-mint? lp-token (- initial-lp-tokens MINIMUM_LIQUIDITY) tx-sender))

      ;; Update state
      (var-set token-a-reserve initial-a)
      (var-set token-b-reserve initial-b)
      (var-set total-lp-supply initial-lp-tokens)
      (var-set pool-initialized true)
      (map-set lp-balances tx-sender (- initial-lp-tokens MINIMUM_LIQUIDITY))

      (ok initial-lp-tokens))))

;; Add liquidity to the pool
(define-public (add-liquidity (token-a-contract <sip-010-trait>)
                             (token-b-contract <sip-010-trait>)
                             (amount-a-desired uint)
                             (amount-b-desired uint)
                             (amount-a-min uint)
                             (amount-b-min uint))
  (begin
    (asserts! (var-get contract-enabled) ERR_UNAUTHORIZED)
    (asserts! (var-get pool-initialized) ERR_POOL_NOT_INITIALIZED)
    (asserts! (and (> amount-a-desired u0) (> amount-b-desired u0)) ERR_ZERO_AMOUNT)

    (let ((reserve-a (var-get token-a-reserve))
          (reserve-b (var-get token-b-reserve))
          (total-supply (var-get total-lp-supply)))

      ;; Calculate optimal amounts
      (let ((amount-b-optimal (/ (* amount-a-desired reserve-b) reserve-a))
            (amount-a-optimal (/ (* amount-b-desired reserve-a) reserve-b)))

        (let ((amount-a (if (<= amount-b-optimal amount-b-desired)
                          amount-a-desired
                          amount-a-optimal))
              (amount-b (if (<= amount-b-optimal amount-b-desired)
                          amount-b-optimal
                          amount-b-desired)))

          ;; Check slippage protection
          (asserts! (and (>= amount-a amount-a-min) (>= amount-b amount-b-min)) ERR_SLIPPAGE_TOO_HIGH)

          ;; Calculate LP tokens to mint
          (let ((lp-tokens (min (/ (* amount-a total-supply) reserve-a)
                               (/ (* amount-b total-supply) reserve-b))))

            ;; Transfer tokens from user
            (try! (contract-call? token-a-contract transfer amount-a tx-sender (as-contract tx-sender) none))
            (try! (contract-call? token-b-contract transfer amount-b tx-sender (as-contract tx-sender) none))

            ;; Mint LP tokens
            (try! (ft-mint? lp-token lp-tokens tx-sender))

            ;; Update reserves and LP balance
            (var-set token-a-reserve (+ reserve-a amount-a))
            (var-set token-b-reserve (+ reserve-b amount-b))
            (var-set total-lp-supply (+ total-supply lp-tokens))
            (map-set lp-balances tx-sender
                    (+ (default-to u0 (map-get? lp-balances tx-sender)) lp-tokens))

            (ok {lp-tokens: lp-tokens, amount-a: amount-a, amount-b: amount-b})))))))

;; Remove liquidity from the pool
(define-public (remove-liquidity (token-a-contract <sip-010-trait>)
                                (token-b-contract <sip-010-trait>)
                                (lp-tokens uint)
                                (amount-a-min uint)
                                (amount-b-min uint))
  (let ((caller tx-sender))
    (begin
      (asserts! (var-get contract-enabled) ERR_UNAUTHORIZED)
      (asserts! (var-get pool-initialized) ERR_POOL_NOT_INITIALIZED)
      (asserts! (> lp-tokens u0) ERR_ZERO_AMOUNT)

      (let ((user-lp-balance (default-to u0 (map-get? lp-balances caller)))
            (reserve-a (var-get token-a-reserve))
            (reserve-b (var-get token-b-reserve))
            (total-supply (var-get total-lp-supply)))

        (asserts! (>= user-lp-balance lp-tokens) ERR_INSUFFICIENT_BALANCE)

        ;; Calculate token amounts to return
        (let ((amount-a (/ (* lp-tokens reserve-a) total-supply))
              (amount-b (/ (* lp-tokens reserve-b) total-supply)))

          ;; Check slippage protection
          (asserts! (and (>= amount-a amount-a-min) (>= amount-b amount-b-min)) ERR_SLIPPAGE_TOO_HIGH)

          ;; Burn LP tokens
          (try! (ft-burn? lp-token lp-tokens caller))

          ;; Transfer tokens to user
          (try! (as-contract (contract-call? token-a-contract transfer amount-a tx-sender caller none)))
          (try! (as-contract (contract-call? token-b-contract transfer amount-b tx-sender caller none)))

          ;; Update state
          (var-set token-a-reserve (- reserve-a amount-a))
          (var-set token-b-reserve (- reserve-b amount-b))
          (var-set total-lp-supply (- total-supply lp-tokens))
          (map-set lp-balances caller (- user-lp-balance lp-tokens))

          (ok {amount-a: amount-a, amount-b: amount-b}))))))

;; Swap token A for token B
(define-public (swap-a-for-b (token-a-contract <sip-010-trait>)
                            (token-b-contract <sip-010-trait>)
                            (amount-a-in uint)
                            (min-amount-b-out uint))
  (let ((caller tx-sender))
    (begin
      (asserts! (var-get contract-enabled) ERR_UNAUTHORIZED)
      (asserts! (var-get pool-initialized) ERR_POOL_NOT_INITIALIZED)
      (asserts! (> amount-a-in u0) ERR_ZERO_AMOUNT)

      (let ((reserve-a (var-get token-a-reserve))
            (reserve-b (var-get token-b-reserve)))

        ;; Calculate output amount using constant product formula with fees
        (let ((amount-a-in-with-fee (- amount-a-in (/ (* amount-a-in TRADING_FEE) FEE_DENOMINATOR)))
              (numerator (* amount-a-in-with-fee reserve-b))
              (denominator (+ reserve-a amount-a-in-with-fee))
              (amount-b-out (/ numerator denominator)))

          ;; Check slippage protection and sufficient liquidity
          (asserts! (>= amount-b-out min-amount-b-out) ERR_SLIPPAGE_TOO_HIGH)
          (asserts! (> reserve-b amount-b-out) ERR_INSUFFICIENT_LIQUIDITY)

          ;; Transfer tokens
          (try! (contract-call? token-a-contract transfer amount-a-in caller (as-contract tx-sender) none))
          (try! (as-contract (contract-call? token-b-contract transfer amount-b-out tx-sender caller none)))

          ;; Update reserves and collect fees
          (let ((fee-amount (/ (* amount-a-in TRADING_FEE) FEE_DENOMINATOR)))
            (var-set token-a-reserve (+ reserve-a amount-a-in))
            (var-set token-b-reserve (- reserve-b amount-b-out))
            (var-set collected-fees-a (+ (var-get collected-fees-a) fee-amount))

            (ok amount-b-out)))))))

;; Swap token B for token A
(define-public (swap-b-for-a (token-a-contract <sip-010-trait>)
                            (token-b-contract <sip-010-trait>)
                            (amount-b-in uint)
                            (min-amount-a-out uint))
  (let ((caller tx-sender))
    (begin
      (asserts! (var-get contract-enabled) ERR_UNAUTHORIZED)
      (asserts! (var-get pool-initialized) ERR_POOL_NOT_INITIALIZED)
      (asserts! (> amount-b-in u0) ERR_ZERO_AMOUNT)

      (let ((reserve-a (var-get token-a-reserve))
            (reserve-b (var-get token-b-reserve)))

        ;; Calculate output amount using constant product formula with fees
        (let ((amount-b-in-with-fee (- amount-b-in (/ (* amount-b-in TRADING_FEE) FEE_DENOMINATOR)))
              (numerator (* amount-b-in-with-fee reserve-a))
              (denominator (+ reserve-b amount-b-in-with-fee))
              (amount-a-out (/ numerator denominator)))

          ;; Check slippage protection and sufficient liquidity
          (asserts! (>= amount-a-out min-amount-a-out) ERR_SLIPPAGE_TOO_HIGH)
          (asserts! (> reserve-a amount-a-out) ERR_INSUFFICIENT_LIQUIDITY)

          ;; Transfer tokens
          (try! (contract-call? token-b-contract transfer amount-b-in caller (as-contract tx-sender) none))
          (try! (as-contract (contract-call? token-a-contract transfer amount-a-out tx-sender caller none)))

          ;; Update reserves and collect fees
          (let ((fee-amount (/ (* amount-b-in TRADING_FEE) FEE_DENOMINATOR)))
            (var-set token-a-reserve (- reserve-a amount-a-out))
            (var-set token-b-reserve (+ reserve-b amount-b-in))
            (var-set collected-fees-b (+ (var-get collected-fees-b) fee-amount))

            (ok amount-a-out)))))))

;; Emergency functions
(define-public (set-contract-enabled (enabled bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-enabled enabled)
    (ok enabled)))

;; Collect accumulated fees (owner only)
(define-public (collect-fees (token-a-contract <sip-010-trait>)
                            (token-b-contract <sip-010-trait>))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)

    (let ((fees-a (var-get collected-fees-a))
          (fees-b (var-get collected-fees-b)))

      ;; Transfer fees to owner
      (if (> fees-a u0)
        (try! (as-contract (contract-call? token-a-contract transfer fees-a tx-sender CONTRACT_OWNER none)))
        true)

      (if (> fees-b u0)
        (try! (as-contract (contract-call? token-b-contract transfer fees-b tx-sender CONTRACT_OWNER none)))
        true)

      ;; Reset fee counters
      (var-set collected-fees-a u0)
      (var-set collected-fees-b u0)

      (ok {fees-a: fees-a, fees-b: fees-b}))))

;; read only functions

;; Get current pool reserves
(define-read-only (get-reserves)
  (ok {reserve-a: (var-get token-a-reserve),
       reserve-b: (var-get token-b-reserve)}))

;; Get LP token balance for a user
(define-read-only (get-lp-balance (user principal))
  (ok (default-to u0 (map-get? lp-balances user))))

;; Get total LP token supply
(define-read-only (get-total-lp-supply)
  (ok (var-get total-lp-supply)))

;; Calculate output amount for a given input (before fees)
(define-read-only (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint))
  (if (or (is-eq amount-in u0) (is-eq reserve-in u0) (is-eq reserve-out u0))
    (err ERR_INSUFFICIENT_LIQUIDITY)
    (let ((amount-in-with-fee (- amount-in (/ (* amount-in TRADING_FEE) FEE_DENOMINATOR)))
          (numerator (* amount-in-with-fee reserve-out))
          (denominator (+ reserve-in amount-in-with-fee)))
      (ok (/ numerator denominator)))))

;; Get pool status
(define-read-only (get-pool-info)
  (ok {
    initialized: (var-get pool-initialized),
    enabled: (var-get contract-enabled),
    reserve-a: (var-get token-a-reserve),
    reserve-b: (var-get token-b-reserve),
    total-lp-supply: (var-get total-lp-supply),
    fees-a: (var-get collected-fees-a),
    fees-b: (var-get collected-fees-b)
  }))

;; Calculate LP tokens to receive for given amounts
(define-read-only (quote-lp-tokens (amount-a uint) (amount-b uint))
  (let ((reserve-a (var-get token-a-reserve))
        (reserve-b (var-get token-b-reserve))
        (total-supply (var-get total-lp-supply)))
    (if (or (is-eq reserve-a u0) (is-eq reserve-b u0))
      (ok (sqrti (* amount-a amount-b)))
      (ok (min (/ (* amount-a total-supply) reserve-a)
               (/ (* amount-b total-supply) reserve-b))))))

;; private functions

;; Calculate square root using approximation method
(define-private (sqrt-approx (n uint))
  (if (< n u2)
    n
    (if (< n u4)
      u1
      (if (< n u9)
        u2
        (if (< n u16)
          u3
          (if (< n u25)
            u4
            (if (< n u36)
              u5
              (if (< n u49)
                u6
                (if (< n u64)
                  u7
                  (if (< n u81)
                    u8
                    (if (< n u100)
                      u9
                      (/ n u10))))))))))))

;; Helper function to get minimum of two values
(define-private (min (a uint) (b uint))
  (if (<= a b) a b))

;; Helper function to get maximum of two values
(define-private (max (a uint) (b uint))
  (if (>= a b) a b))
