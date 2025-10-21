;; SynthStack: Collateralized Synthetic Asset Protocol Smart Contract
;; A decentralized protocol enabling users to mint synthetic assets by locking STX as collateral.
;; Synthetic assets track real-world asset prices through oracle feeds while maintaining
;; overcollateralization to ensure system solvency and liquidation safety.

;; Contract deployer address
(define-constant deployer-address tx-sender)

;; Error codes for various failure conditions
(define-constant ERR-OWNER-RESTRICTED (err u100))
(define-constant ERR-COLLATERAL-INSUFFICIENT (err u101))
(define-constant ERR-MINT-BELOW-MINIMUM (err u102))
(define-constant ERR-MINT-ABOVE-MAXIMUM (err u103))
(define-constant ERR-ASSET-NOT-SUPPORTED (err u104))
(define-constant ERR-COLLATERAL-RATIO-UNSAFE (err u105))
(define-constant ERR-POSITION-NOT-FOUND (err u106))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u107))
(define-constant ERR-PRICE-DATA-STALE (err u108))
(define-constant ERR-TRANSFER-OPERATION-FAILED (err u109))
(define-constant ERR-POSITION-STILL-ACTIVE (err u110))
(define-constant ERR-FEE-RATE-INVALID (err u111))
(define-constant ERR-GOVERNOR-RESTRICTED (err u112))
(define-constant ERR-ORACLE-RESTRICTED (err u113))
(define-constant ERR-CONTRACT-PAUSED (err u114))
(define-constant ERR-COOLDOWN-NOT-ELAPSED (err u115))
(define-constant ERR-INVALID-PARAMETER (err u116))

;; Collateralization requirements (150% = 1.5x overcollateralization)
(define-constant minimum-collateral-percentage u150)

;; Position size limits in microSTX (1 STX = 1,000,000 microSTX)
(define-constant minimum-synthetic-mint-amount u100000000)
(define-constant maximum-synthetic-mint-amount u10000000000000)

;; Oracle price freshness requirement (approximately 24 hours in blocks)
(define-constant maximum-price-age-blocks u144)

;; Maximum cooldown period (approximately 1 week in blocks)
(define-constant maximum-cooldown-blocks u1008)

;; Fee rates stored as basis points where 100 basis points = 1%
(define-data-var fee-rate-on-minting uint u50)
(define-data-var fee-rate-on-redemption uint u25)
(define-data-var penalty-rate-on-liquidation uint u500)

;; Accumulated protocol revenue from fees
(define-data-var accumulated-protocol-revenue uint u0)

;; Emergency pause mechanism for critical situations
(define-data-var is-protocol-paused bool false)

;; Time delays for preventing flash loan attacks (measured in blocks)
(define-data-var blocks-required-for-redemption uint u10)

;; Registry of addresses authorized to modify protocol parameters
(define-map governance-authorization-registry 
  { governor-address: principal }
  { parameter-modification-allowed: bool }
)

;; Registry of addresses authorized to update price feeds
(define-map oracle-authorization-registry
  { oracle-address: principal }
  { price-update-allowed: bool }
)

;; Configuration for each supported synthetic asset type
(define-map synthetic-asset-configuration
  { asset-identifier: (string-ascii 10) }
  { 
    currently-enabled: bool,
    decimal-precision: uint
  }
)

;; Current price data for each synthetic asset
(define-map oracle-price-feeds
  { asset-identifier: (string-ascii 10) }
  {
    current-price-value: uint,
    block-height-updated: uint,
    oracle-provider-address: principal
  }
)

;; Individual user positions tracking collateral and minted synthetics
(define-map collateralized-positions
  { position-owner: principal, asset-identifier: (string-ascii 10) }
  {
    locked-collateral-amount: uint,
    minted-synthetic-amount: uint,
    position-opened-at-block: uint,
    position-modified-at-block: uint
  }
)

;; Aggregate statistics across all users for each asset
(define-map aggregate-asset-statistics
  { asset-identifier: (string-ascii 10) }
  {
    sum-of-locked-collateral: uint,
    sum-of-minted-synthetics: uint
  }
)

;; Authorize a new address to modify protocol parameters
(define-public (authorize-governance-address (governor-address principal))
  (begin
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (not (is-eq governor-address tx-sender)) ERR-INVALID-PARAMETER)
    (asserts! (not (is-eq governor-address deployer-address)) ERR-INVALID-PARAMETER)
    (ok (map-set governance-authorization-registry
      { governor-address: governor-address }
      { parameter-modification-allowed: true }
    ))
  )
)

;; Revoke governance authorization from an address
(define-public (revoke-governance-authorization (governor-address principal))
  (let
    (
      (auth-key { governor-address: governor-address })
      (existing-auth (map-get? governance-authorization-registry auth-key))
    )
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (is-some existing-auth) ERR-INVALID-PARAMETER)
    (map-delete governance-authorization-registry auth-key)
    (ok true)
  )
)

;; Grant price update authority to an oracle address
(define-public (authorize-oracle-address (oracle-address principal))
  (begin
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (not (is-eq oracle-address tx-sender)) ERR-INVALID-PARAMETER)
    (ok (map-set oracle-authorization-registry
      { oracle-address: oracle-address }
      { price-update-allowed: true }
    ))
  )
)

;; Remove oracle authorization from an address
(define-public (revoke-oracle-authorization (oracle-address principal))
  (let
    (
      (auth-key { oracle-address: oracle-address })
      (existing-auth (map-get? oracle-authorization-registry auth-key))
    )
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (is-some existing-auth) ERR-INVALID-PARAMETER)
    (map-delete oracle-authorization-registry auth-key)
    (ok true)
  )
)

;; Enable or disable all protocol operations for emergency situations
(define-public (modify-pause-state (should-pause bool))
  (begin
    (asserts! (check-governance-authorization) ERR-GOVERNOR-RESTRICTED)
    (var-set is-protocol-paused should-pause)
    (ok should-pause)
  )
)

;; Adjust protocol fee rates within acceptable ranges
(define-public (adjust-fee-parameters 
    (updated-minting-fee uint) 
    (updated-redemption-fee uint) 
    (updated-liquidation-penalty uint))
  (begin
    (asserts! (check-governance-authorization) ERR-GOVERNOR-RESTRICTED)
    (asserts! (and (<= updated-minting-fee u500) (<= updated-redemption-fee u500)) ERR-FEE-RATE-INVALID)
    (asserts! (<= updated-liquidation-penalty u1000) ERR-FEE-RATE-INVALID)
    (var-set fee-rate-on-minting updated-minting-fee)
    (var-set fee-rate-on-redemption updated-redemption-fee)
    (var-set penalty-rate-on-liquidation updated-liquidation-penalty)
    (ok true)
  )
)

;; Modify time delay requirements for position operations
(define-public (adjust-cooldown-parameters (updated-redemption-cooldown uint))
  (begin
    (asserts! (check-governance-authorization) ERR-GOVERNOR-RESTRICTED)
    (asserts! (<= updated-redemption-cooldown maximum-cooldown-blocks) ERR-INVALID-PARAMETER)
    (asserts! (> updated-redemption-cooldown u0) ERR-INVALID-PARAMETER)
    (var-set blocks-required-for-redemption updated-redemption-cooldown)
    (ok true)
  )
)

;; Transfer accumulated protocol fees to specified recipient
(define-public (transfer-accumulated-fees (recipient-address principal))
  (let
    (
      (total-fees-available (var-get accumulated-protocol-revenue))
    )
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (> total-fees-available u0) ERR-COLLATERAL-INSUFFICIENT)
    (asserts! (not (is-eq recipient-address (as-contract tx-sender))) ERR-INVALID-PARAMETER)
    (var-set accumulated-protocol-revenue u0)
    (try! (as-contract (stx-transfer? total-fees-available (as-contract tx-sender) recipient-address)))
    (ok total-fees-available)
  )
)

;; Register a new synthetic asset type in the protocol
(define-public (register-synthetic-asset (asset-identifier (string-ascii 10)) (decimal-precision uint))
  (begin
    (asserts! (is-eq tx-sender deployer-address) ERR-OWNER-RESTRICTED)
    (asserts! (> (len asset-identifier) u0) ERR-INVALID-PARAMETER)
    (asserts! (and (>= decimal-precision u6) (<= decimal-precision u18)) ERR-INVALID-PARAMETER)
    (asserts! (is-none (map-get? synthetic-asset-configuration { asset-identifier: asset-identifier })) ERR-INVALID-PARAMETER)
    (map-set synthetic-asset-configuration
      { asset-identifier: asset-identifier }
      {
        currently-enabled: true,
        decimal-precision: decimal-precision
      }
    )
    (map-set aggregate-asset-statistics
      { asset-identifier: asset-identifier }
      {
        sum-of-locked-collateral: u0,
        sum-of-minted-synthetics: u0
      }
    )
    (ok true)
  )
)

;; Update price feed data for a synthetic asset
(define-public (submit-price-update (asset-identifier (string-ascii 10)) (new-price-value uint))
  (let
    (
      (asset-config (unwrap! (retrieve-asset-configuration asset-identifier) ERR-ASSET-NOT-SUPPORTED))
      (existing-price-data (default-to 
                            { current-price-value: u0, block-height-updated: u0, oracle-provider-address: deployer-address }
                            (map-get? oracle-price-feeds { asset-identifier: asset-identifier })))
    )
    (asserts! (check-oracle-authorization) ERR-ORACLE-RESTRICTED)
    (asserts! (is-eq (get currently-enabled asset-config) true) ERR-ASSET-NOT-SUPPORTED)
    (asserts! (> new-price-value u0) ERR-INVALID-PARAMETER)
    (asserts! (< new-price-value u1000000000000000000) ERR-INVALID-PARAMETER)
    (map-set oracle-price-feeds
      { asset-identifier: asset-identifier }
      {
        current-price-value: new-price-value,
        block-height-updated: block-height,
        oracle-provider-address: tx-sender
      }
    )
    (ok new-price-value)
  )
)

;; Retrieve current price ensuring data freshness
(define-read-only (fetch-current-asset-price (asset-identifier (string-ascii 10)))
  (let
    (
      (price-feed-data (unwrap! (map-get? oracle-price-feeds { asset-identifier: asset-identifier }) ERR-ASSET-NOT-SUPPORTED))
      (last-update-block (get block-height-updated price-feed-data))
      (blocks-since-update (- block-height last-update-block))
    )
    (asserts! (< blocks-since-update maximum-price-age-blocks) ERR-PRICE-DATA-STALE)
    (ok {
      current-price-value: (get current-price-value price-feed-data),
      block-height-updated: last-update-block
    })
  )
)

;; Calculate fee amount from principal using basis points
(define-read-only (compute-fee-amount (principal-amount uint) (fee-basis-points uint))
  (/ (* principal-amount fee-basis-points) u10000)
)

;; Create or expand a collateralized synthetic position
(define-public (create-synthetic-position 
    (asset-identifier (string-ascii 10)) 
    (collateral-deposit-amount uint) 
    (synthetic-mint-amount uint))
  (let
    (
      (asset-config (unwrap! (retrieve-asset-configuration asset-identifier) ERR-ASSET-NOT-SUPPORTED))
      (price-data (unwrap! (fetch-current-asset-price asset-identifier) ERR-ASSET-NOT-SUPPORTED))
      (current-asset-price (get current-price-value price-data))
      (minting-fee-amount (compute-fee-amount collateral-deposit-amount (var-get fee-rate-on-minting)))
      (net-collateral-locked (- collateral-deposit-amount minting-fee-amount))
      (total-collateral-value (* net-collateral-locked u100000000))
      (total-synthetic-value (* synthetic-mint-amount current-asset-price))
      (resulting-collateral-ratio (/ (* total-collateral-value u100) total-synthetic-value))
      (position-key { position-owner: tx-sender, asset-identifier: asset-identifier })
      (asset-stats-key { asset-identifier: asset-identifier })
      (current-aggregate-stats (default-to { sum-of-locked-collateral: u0, sum-of-minted-synthetics: u0 } 
                      (map-get? aggregate-asset-statistics asset-stats-key)))
      (current-user-position (map-get? collateralized-positions position-key))
    )
    (asserts! (not (var-get is-protocol-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (> collateral-deposit-amount u0) ERR-COLLATERAL-INSUFFICIENT)
    (asserts! (>= synthetic-mint-amount minimum-synthetic-mint-amount) ERR-MINT-BELOW-MINIMUM)
    (asserts! (<= synthetic-mint-amount maximum-synthetic-mint-amount) ERR-MINT-ABOVE-MAXIMUM)
    (asserts! (>= resulting-collateral-ratio minimum-collateral-percentage) ERR-COLLATERAL-INSUFFICIENT)
    (asserts! (is-eq (get currently-enabled asset-config) true) ERR-ASSET-NOT-SUPPORTED)
    (try! (stx-transfer? collateral-deposit-amount tx-sender (as-contract tx-sender)))
    (var-set accumulated-protocol-revenue (+ (var-get accumulated-protocol-revenue) minting-fee-amount))
    (match current-user-position
      existing-position
      (map-set collateralized-positions
        position-key
        {
          locked-collateral-amount: (+ (get locked-collateral-amount existing-position) net-collateral-locked),
          minted-synthetic-amount: (+ (get minted-synthetic-amount existing-position) synthetic-mint-amount),
          position-opened-at-block: (get position-opened-at-block existing-position),
          position-modified-at-block: block-height
        }
      )
      (map-set collateralized-positions
        position-key
        {
          locked-collateral-amount: net-collateral-locked,
          minted-synthetic-amount: synthetic-mint-amount,
          position-opened-at-block: block-height,
          position-modified-at-block: block-height
        }
      )
    )
    (map-set aggregate-asset-statistics
      asset-stats-key
      {
        sum-of-locked-collateral: (+ (get sum-of-locked-collateral current-aggregate-stats) net-collateral-locked),
        sum-of-minted-synthetics: (+ (get sum-of-minted-synthetics current-aggregate-stats) synthetic-mint-amount)
      }
    )
    (ok synthetic-mint-amount)
  )
)

;; Increase collateral in an existing position
(define-public (deposit-additional-collateral (asset-identifier (string-ascii 10)) (additional-amount uint))
  (let
    (
      (position-key { position-owner: tx-sender, asset-identifier: asset-identifier })
      (current-position (unwrap! (map-get? collateralized-positions position-key) ERR-POSITION-NOT-FOUND))
      (asset-stats-key { asset-identifier: asset-identifier })
      (current-aggregate-stats (default-to { sum-of-locked-collateral: u0, sum-of-minted-synthetics: u0 }
                      (map-get? aggregate-asset-statistics asset-stats-key)))
      (updated-collateral-total (+ (get locked-collateral-amount current-position) additional-amount))
    )
    (asserts! (not (var-get is-protocol-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (> additional-amount u0) ERR-INVALID-PARAMETER)
    (try! (stx-transfer? additional-amount tx-sender (as-contract tx-sender)))
    (map-set collateralized-positions
      position-key
      {
        locked-collateral-amount: updated-collateral-total,
        minted-synthetic-amount: (get minted-synthetic-amount current-position),
        position-opened-at-block: (get position-opened-at-block current-position),
        position-modified-at-block: block-height
      }
    )
    (map-set aggregate-asset-statistics
      asset-stats-key
      {
        sum-of-locked-collateral: (+ (get sum-of-locked-collateral current-aggregate-stats) additional-amount),
        sum-of-minted-synthetics: (get sum-of-minted-synthetics current-aggregate-stats)
      }
    )
    (ok updated-collateral-total)
  )
)

;; Burn synthetic assets and withdraw proportional collateral
(define-public (burn-synthetic-assets (asset-identifier (string-ascii 10)) (synthetic-burn-amount uint))
  (let
    (
      (position-key { position-owner: tx-sender, asset-identifier: asset-identifier })
      (current-position (unwrap! (map-get? collateralized-positions position-key) ERR-POSITION-NOT-FOUND))
      (asset-stats-key { asset-identifier: asset-identifier })
      (current-aggregate-stats (default-to { sum-of-locked-collateral: u0, sum-of-minted-synthetics: u0 }
                       (map-get? aggregate-asset-statistics asset-stats-key)))
      (total-synthetic-in-position (get minted-synthetic-amount current-position))
      (total-collateral-in-position (get locked-collateral-amount current-position))
      (last-modification-block (get position-modified-at-block current-position))
      (blocks-elapsed-since-update (- block-height last-modification-block))
    )
    (asserts! (not (var-get is-protocol-paused)) ERR-CONTRACT-PAUSED)
    (asserts! (>= blocks-elapsed-since-update (var-get blocks-required-for-redemption)) ERR-COOLDOWN-NOT-ELAPSED)
    (asserts! (> synthetic-burn-amount u0) ERR-INVALID-PARAMETER)
    (asserts! (<= synthetic-burn-amount total-synthetic-in-position) ERR-COLLATERAL-INSUFFICIENT)
    (let
      (
        (burn-ratio-scaled (/ (* synthetic-burn-amount u100000000) total-synthetic-in-position))
        (collateral-released (/ (* total-collateral-in-position burn-ratio-scaled) u100000000))
        (redemption-fee-amount (compute-fee-amount collateral-released (var-get fee-rate-on-redemption)))
        (net-collateral-returned (- collateral-released redemption-fee-amount))
        (synthetic-remaining (- total-synthetic-in-position synthetic-burn-amount))
        (collateral-remaining (- total-collateral-in-position collateral-released))
      )
      (var-set accumulated-protocol-revenue (+ (var-get accumulated-protocol-revenue) redemption-fee-amount))
      (if (is-eq synthetic-remaining u0)
        (begin
          (map-delete collateralized-positions position-key)
          (map-set aggregate-asset-statistics
            asset-stats-key
            {
              sum-of-locked-collateral: (- (get sum-of-locked-collateral current-aggregate-stats) total-collateral-in-position),
              sum-of-minted-synthetics: (- (get sum-of-minted-synthetics current-aggregate-stats) total-synthetic-in-position)
            }
          )
        )
        (begin
          (map-set collateralized-positions
            position-key
            {
              locked-collateral-amount: collateral-remaining,
              minted-synthetic-amount: synthetic-remaining,
              position-opened-at-block: (get position-opened-at-block current-position),
              position-modified-at-block: block-height
            }
          )
          (map-set aggregate-asset-statistics
            asset-stats-key
            {
              sum-of-locked-collateral: (- (get sum-of-locked-collateral current-aggregate-stats) collateral-released),
              sum-of-minted-synthetics: (- (get sum-of-minted-synthetics current-aggregate-stats) synthetic-burn-amount)
            }
          )
        )
      )
      (try! (as-contract (stx-transfer? net-collateral-returned (as-contract tx-sender) tx-sender)))
      (ok {
        synthetic-amount-burned: synthetic-burn-amount,
        collateral-amount-returned: net-collateral-returned,
        redemption-fee-charged: redemption-fee-amount
      })
    )
  )
)

;; Calculate the collateralization health ratio of a position
(define-read-only (compute-position-health-ratio 
    (collateral-locked uint) 
    (synthetic-minted uint) 
    (asset-current-price uint))
  (let
    (
      (value-of-collateral (* collateral-locked u100000000))
      (value-of-synthetics (* synthetic-minted asset-current-price))
    )
    (/ (* value-of-collateral u100) value-of-synthetics)
  )
)

;; Verify if caller has governance privileges
(define-read-only (check-governance-authorization)
  (or 
    (is-eq tx-sender deployer-address)
    (is-some (map-get? governance-authorization-registry { governor-address: tx-sender }))
  )
)

;; Verify if caller has oracle privileges
(define-read-only (check-oracle-authorization)
  (or 
    (is-eq tx-sender deployer-address)
    (is-some (map-get? oracle-authorization-registry { oracle-address: tx-sender }))
  )
)

;; Retrieve position data for a specific user and asset
(define-read-only (fetch-user-position (user-address principal) (asset-identifier (string-ascii 10)))
  (map-get? collateralized-positions { position-owner: user-address, asset-identifier: asset-identifier })
)

;; Get detailed position information including timestamps
(define-read-only (fetch-position-details (user-address principal) (asset-identifier (string-ascii 10)))
  (let
    (
      (position-data (unwrap! (map-get? collateralized-positions { position-owner: user-address, asset-identifier: asset-identifier }) ERR-POSITION-NOT-FOUND))
    )
    (ok {
      locked-collateral-amount: (get locked-collateral-amount position-data),
      minted-synthetic-amount: (get minted-synthetic-amount position-data),
      position-opened-at-block: (get position-opened-at-block position-data),
      position-modified-at-block: (get position-modified-at-block position-data)
    })
  )
)

;; Calculate and return current collateralization ratio for a position
(define-public (evaluate-position-health (user-address principal) (asset-identifier (string-ascii 10)))
  (let
    (
      (position-data (unwrap! (map-get? collateralized-positions { position-owner: user-address, asset-identifier: asset-identifier }) ERR-POSITION-NOT-FOUND))
      (price-data (unwrap! (fetch-current-asset-price asset-identifier) ERR-ASSET-NOT-SUPPORTED))
      (current-asset-price (get current-price-value price-data))
    )
    (ok (compute-position-health-ratio 
          (get locked-collateral-amount position-data) 
          (get minted-synthetic-amount position-data) 
          current-asset-price))
  )
)

;; Retrieve synthetic asset configuration
(define-read-only (retrieve-asset-configuration (asset-identifier (string-ascii 10)))
  (map-get? synthetic-asset-configuration { asset-identifier: asset-identifier })
)

;; Retrieve aggregate statistics for an asset
(define-read-only (retrieve-asset-statistics (asset-identifier (string-ascii 10)))
  (map-get? aggregate-asset-statistics { asset-identifier: asset-identifier })
)

;; Retrieve current price data for an asset
(define-read-only (retrieve-current-price-data (asset-identifier (string-ascii 10)))
  (map-get? oracle-price-feeds { asset-identifier: asset-identifier })
)

;; Get total accumulated protocol fees
(define-read-only (fetch-total-protocol-revenue)
  (var-get accumulated-protocol-revenue)
)

;; Get all current fee rate configurations
(define-read-only (fetch-fee-rate-configuration)
  {
    fee-rate-on-minting: (var-get fee-rate-on-minting),
    fee-rate-on-redemption: (var-get fee-rate-on-redemption),
    penalty-rate-on-liquidation: (var-get penalty-rate-on-liquidation)
  }
)

;; Get all protocol configuration parameters
(define-read-only (fetch-protocol-configuration)
  {
    is-protocol-paused: (var-get is-protocol-paused),
    minimum-collateral-percentage: minimum-collateral-percentage,
    blocks-required-for-redemption: (var-get blocks-required-for-redemption),
    maximum-price-age-blocks: maximum-price-age-blocks
  }
)