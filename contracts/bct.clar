;; Bonding Curve Token Protocol
;; Automated market maker with continuous pricing

(define-trait token-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 10) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

(define-constant ADMIN tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_BELOW_MINIMUM (err u301))
(define-constant ERR_INVALID_INPUT (err u302))
(define-constant ERR_MARKET_CLOSED (err u303))
(define-constant ERR_ALREADY_CURATOR (err u304))
(define-constant ERR_NOT_CURATOR (err u305))
(define-constant ERR_BAD_ADDRESS (err u306))
(define-constant ERR_DUPLICATE_TX (err u307))

(define-fungible-token curve-token u100000000000000)

(define-data-var project-name (string-ascii 32) "BondingCurve")
(define-data-var project-ticker (string-ascii 10) "BCT")
(define-data-var decimal-places uint u6)
(define-data-var metadata-uri (optional (string-utf8 256)) none)
(define-data-var trading-enabled bool true)
(define-data-var reserve-balance uint u0)
(define-data-var curve-slope uint u1000000)

(define-map curators principal bool)
(define-map buy-orders 
  { order-id: (buff 32), market-type: uint }
  { 
    buyer: principal,
    payment-info: (buff 64),
    tokens-purchased: uint,
    price-paid: uint,
    order-time: uint,
    filled: bool
  }
)

(define-map sell-orders
  { order-id: (buff 32), market-type: uint }
  {
    seller: principal,
    tokens-sold: uint,
    payout: uint,
    order-time: uint,
    settled: bool
  }
)

(define-data-var order-sequence uint u0)

(define-private (check-valid-address (addr principal))
  (not (is-eq addr (as-contract tx-sender)))
)

(define-read-only (get-name)
  (ok (var-get project-name))
)

(define-read-only (get-symbol)
  (ok (var-get project-ticker))
)

(define-read-only (get-decimals)
  (ok (var-get decimal-places))
)

(define-read-only (get-balance (wallet principal))
  (ok (ft-get-balance curve-token wallet))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply curve-token))
)

(define-read-only (get-token-uri)
  (ok (var-get metadata-uri))
)

(define-read-only (check-curator (address principal))
  (default-to false (map-get? curators address))
)

(define-read-only (is-market-open)
  (ok (var-get trading-enabled))
)

(define-read-only (get-buy-order (order-id (buff 32)) (market-type uint))
  (map-get? buy-orders { order-id: order-id, market-type: market-type })
)

(define-read-only (get-sell-order (order-id (buff 32)) (market-type uint))
  (map-get? sell-orders { order-id: order-id, market-type: market-type })
)

(define-read-only (get-reserve)
  (ok (var-get reserve-balance))
)

(define-read-only (calculate-price (supply uint))
  (ok (* supply (var-get curve-slope)))
)

(define-public (transfer (tokens uint) (from principal) (to principal) (note (optional (buff 34))))
  (begin
    (asserts! (or (is-eq tx-sender from) (is-eq contract-caller from)) ERR_NOT_AUTHORIZED)
    (asserts! (> tokens u0) ERR_INVALID_INPUT)
    (asserts! (check-valid-address to) ERR_BAD_ADDRESS)
    (try! (ft-transfer? curve-token tokens from to))
    (match note msg (print msg) 0x)
    (ok true)
  )
)

(define-public (buy-tokens (payment uint) (market-type uint) (payment-ref (buff 64)))
  (let
    (
      (seq (var-get order-sequence))
      (order-hash (sha256 (concat 
                     (concat (unwrap-panic (to-consensus-buff? tx-sender)) 
                             (unwrap-panic (to-consensus-buff? payment))) 
                     (unwrap-panic (to-consensus-buff? seq)))))
      (current-supply (ft-get-supply curve-token))
      (tokens-to-mint payment)
    )
    (asserts! (var-get trading-enabled) ERR_MARKET_CLOSED)
    (asserts! (> payment u0) ERR_INVALID_INPUT)
    (asserts! (> market-type u0) ERR_INVALID_INPUT)
    (asserts! (> (len payment-ref) u0) ERR_BAD_ADDRESS)
    (asserts! (is-none (map-get? buy-orders { order-id: order-hash, market-type: market-type })) ERR_DUPLICATE_TX)
    
    (try! (ft-mint? curve-token tokens-to-mint tx-sender))
    (var-set reserve-balance (+ (var-get reserve-balance) payment))
    
    (map-set buy-orders
      { order-id: order-hash, market-type: market-type }
      {
        buyer: tx-sender,
        payment-info: payment-ref,
        tokens-purchased: tokens-to-mint,
        price-paid: payment,
        order-time: block-height,
        filled: true
      }
    )
    
    (var-set order-sequence (+ seq u1))
    
    (print {
      action: "tokens-bought",
      order-hash: order-hash,
      buyer: tx-sender,
      tokens: tokens-to-mint,
      payment: payment
    })
    
    (ok order-hash)
  )
)

(define-public (sell-tokens (tokens uint) (market-type uint))
  (let
    (
      (seq (var-get order-sequence))
      (order-hash (sha256 (concat 
                     (concat (unwrap-panic (to-consensus-buff? tx-sender)) 
                             (unwrap-panic (to-consensus-buff? tokens))) 
                     (unwrap-panic (to-consensus-buff? seq)))))
      (payout-amount tokens)
    )
    (asserts! (var-get trading-enabled) ERR_MARKET_CLOSED)
    (asserts! (> tokens u0) ERR_INVALID_INPUT)
    (asserts! (>= (var-get reserve-balance) payout-amount) ERR_BELOW_MINIMUM)
    (asserts! (is-none (map-get? sell-orders { order-id: order-hash, market-type: market-type })) ERR_DUPLICATE_TX)
    
    (try! (ft-burn? curve-token tokens tx-sender))
    (var-set reserve-balance (- (var-get reserve-balance) payout-amount))
    
    (map-set sell-orders
      { order-id: order-hash, market-type: market-type }
      {
        seller: tx-sender,
        tokens-sold: tokens,
        payout: payout-amount,
        order-time: block-height,
        settled: true
      }
    )
    
    (var-set order-sequence (+ seq u1))
    
    (print {
      action: "tokens-sold",
      order-hash: order-hash,
      seller: tx-sender,
      tokens: tokens,
      payout: payout-amount
    })
    
    (ok true)
  )
)

(define-public (designate-curator (curator principal))
  (begin
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    (asserts! (check-valid-address curator) ERR_BAD_ADDRESS)
    (ok (map-set curators curator true))
  )
)

(define-public (revoke-curator (curator principal))
  (begin
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    (asserts! (check-valid-address curator) ERR_BAD_ADDRESS)
    (ok (map-set curators curator false))
  )
)

(define-public (toggle-market)
  (begin
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    (ok (var-set trading-enabled (not (var-get trading-enabled))))
  )
)

(define-public (update-metadata (new-uri (optional (string-utf8 256))))
  (begin
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    (match new-uri
      uri (var-set metadata-uri (some uri))
      (var-set metadata-uri none)
    )
    (ok true)
  )
)

(define-public (adjust-curve (new-slope uint))
  (begin
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    (asserts! (> new-slope u0) ERR_INVALID_INPUT)
    (var-set curve-slope new-slope)
    (ok true)
  )
)

(begin
  (try! (ft-mint? curve-token u5000000000000 ADMIN))
  (var-set reserve-balance u5000000000000)
)