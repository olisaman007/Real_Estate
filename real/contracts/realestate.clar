;; Real Estate Tokenization Platform
;; Fractional ownership and investment in real estate properties

;; Constants
(define-constant PLATFORM_MANAGER tx-sender)
(define-constant ERR_UNAUTHORIZED_USER (err u600))
(define-constant ERR_PROPERTY_NOT_FOUND (err u601))
(define-constant ERR_INSUFFICIENT_TOKENS (err u602))
(define-constant ERR_INVALID_PROPERTY_DATA (err u603))
(define-constant ERR_INVESTMENT_CLOSED (err u604))
(define-constant ERR_MINIMUM_INVESTMENT (err u605))
(define-constant ERR_PROPERTY_NOT_VERIFIED (err u606))

;; Data Variables
(define-data-var next-property-id uint u1)
(define-data-var next-investment-id uint u1)
(define-data-var minimum-investment-amount uint u1000000) ;; 1 STX minimum

;; Data Maps
(define-map property-listings
  { property-id: uint }
  {
    property-owner: principal,
    property-address: (string-ascii 200),
    property-type: uint, ;; 1=residential, 2=commercial, 3=industrial, 4=land
    total-value: uint,
    token-supply: uint,
    tokens-sold: uint,
    price-per-token: uint,
    listing-date: uint,
    investment-deadline: uint,
    property-description: (string-ascii 400),
    location-coordinates: (string-ascii 50),
    square-footage: uint,
    year-built: uint,
    rental-yield: uint, ;; Annual percentage
    is-verified: bool,
    verification-documents: (string-ascii 100)
  }
)

(define-map token-ownership
  { property-id: uint, investor: principal }
  {
    tokens-owned: uint,
    investment-amount: uint,
    purchase-date: uint,
    dividend-earned: uint,
    voting-power: uint
  }
)

(define-map property-investments
  { investment-id: uint }
  {
    property-id: uint,
    investor: principal,
    investment-amount: uint,
    tokens-purchased: uint,
    investment-timestamp: uint,
    investment-status: uint ;; 1=active, 2=sold, 3=transferred
  }
)

(define-map verified-appraisers
  { appraiser: principal }
  {
    appraiser-name: (string-ascii 100),
    license-number: (string-ascii 50),
    certification-level: uint,
    properties-appraised: uint,
    average-accuracy: uint,
    is-authorized: bool,
    registration-date: uint
  }
)

(define-map property-valuations
  { property-id: uint }
  {
    appraiser: principal,
    appraised-value: uint,
    appraisal-date: uint,
    market-conditions: (string-ascii 200),
    comparable-properties: (string-ascii 300),
    valuation-method: uint, ;; 1=comparative, 2=income, 3=cost
    confidence-level: uint
  }
)

(define-map rental-income-distribution
  { property-id: uint, distribution-period: uint }
  {
    total-rental-income: uint,
    distribution-date: uint,
    income-per-token: uint,
    maintenance-costs: uint,
    net-distributable-income: uint,
    distribution-status: uint ;; 1=calculated, 2=distributed
  }
)

;; Validation Functions
(define-private (is-valid-description (desc (string-ascii 400)))
  (and (> (len desc) u0) (<= (len desc) u400)))

(define-private (is-valid-coordinates (coords (string-ascii 50)))
  (and (> (len coords) u0) (<= (len coords) u50)))

(define-private (is-valid-year-built (year uint))
  (and (>= year u1800) (<= year u2030))) ;; Reasonable year range

(define-private (is-valid-rental-yield (yield uint))
  (<= yield u5000)) ;; Max 50% annual yield (in basis points)

(define-private (is-valid-verification-docs (docs (string-ascii 100)))
  (and (> (len docs) u0) (<= (len docs) u100)))

(define-private (is-valid-property-id-input (property-id uint))
  (and (> property-id u0) (< property-id (var-get next-property-id))))

;; Property Listing
(define-public (list-property-for-tokenization
  (property-address (string-ascii 200))
  (property-type uint)
  (total-value uint)
  (token-supply uint)
  (price-per-token uint)
  (investment-deadline uint)
  (property-description (string-ascii 400))
  (location-coordinates (string-ascii 50))
  (square-footage uint)
  (year-built uint)
  (rental-yield uint)
  (verification-documents (string-ascii 100)))
  (let ((property-id (var-get next-property-id)))
    (asserts! (> (len property-address) u0) ERR_INVALID_PROPERTY_DATA)
    (asserts! (and (>= property-type u1) (<= property-type u4)) ERR_INVALID_PROPERTY_DATA)
    (asserts! (> total-value u0) ERR_INVALID_PROPERTY_DATA)
    (asserts! (> token-supply u0) ERR_INVALID_PROPERTY_DATA)
    (asserts! (> price-per-token u0) ERR_INVALID_PROPERTY_DATA)
    (asserts! (> investment-deadline stacks-block-height) ERR_INVALID_PROPERTY_DATA)
    (asserts! (is-valid-description property-description) ERR_INVALID_PROPERTY_DATA)
    (asserts! (is-valid-coordinates location-coordinates) ERR_INVALID_PROPERTY_DATA)
    (asserts! (> square-footage u0) ERR_INVALID_PROPERTY_DATA)
    (asserts! (is-valid-year-built year-built) ERR_INVALID_PROPERTY_DATA)
    (asserts! (is-valid-rental-yield rental-yield) ERR_INVALID_PROPERTY_DATA)
    (asserts! (is-valid-verification-docs verification-documents) ERR_INVALID_PROPERTY_DATA)
    
    (map-set property-listings
      { property-id: property-id }
      {
        property-owner: tx-sender,
        property-address: property-address,
        property-type: property-type,
        total-value: total-value,
        token-supply: token-supply,
        tokens-sold: u0,
        price-per-token: price-per-token,
        listing-date: stacks-block-height,
        investment-deadline: investment-deadline,
        property-description: property-description,
        location-coordinates: location-coordinates,
        square-footage: square-footage,
        year-built: year-built,
        rental-yield: rental-yield,
        is-verified: false,
        verification-documents: verification-documents
      }
    )
    
    (var-set next-property-id (+ property-id u1))
    (ok property-id)
  )
)

(define-public (invest-in-property
  (property-id uint)
  (investment-amount uint))
  (let ((property-id-validated (begin 
                                  (asserts! (is-valid-property-id-input property-id) ERR_PROPERTY_NOT_FOUND)
                                  property-id))
        (property (unwrap! (map-get? property-listings { property-id: property-id-validated }) ERR_PROPERTY_NOT_FOUND))
        (investment-id (var-get next-investment-id))
        (tokens-to-purchase (/ investment-amount (get price-per-token property))))
    (asserts! (get is-verified property) ERR_PROPERTY_NOT_VERIFIED)
    (asserts! (>= investment-amount (var-get minimum-investment-amount)) ERR_MINIMUM_INVESTMENT)
    (asserts! (> (get investment-deadline property) stacks-block-height) ERR_INVESTMENT_CLOSED)
    (asserts! (<= (+ (get tokens-sold property) tokens-to-purchase) (get token-supply property)) ERR_INSUFFICIENT_TOKENS)
    
    ;; Update property tokens sold
    (map-set property-listings
      { property-id: property-id-validated }
      (merge property { tokens-sold: (+ (get tokens-sold property) tokens-to-purchase) })
    )
    
    ;; Record investment
    (map-set property-investments
      { investment-id: investment-id }
      {
        property-id: property-id-validated,
        investor: tx-sender,
        investment-amount: investment-amount,
        tokens-purchased: tokens-to-purchase,
        investment-timestamp: stacks-block-height,
        investment-status: u1
      }
    )
    
    ;; Update token ownership
    (match (map-get? token-ownership { property-id: property-id-validated, investor: tx-sender })
      existing-ownership
        (map-set token-ownership
          { property-id: property-id-validated, investor: tx-sender }
          (merge existing-ownership 
            { 
              tokens-owned: (+ (get tokens-owned existing-ownership) tokens-to-purchase),
              investment-amount: (+ (get investment-amount existing-ownership) investment-amount)
            }
          )
        )
      (map-set token-ownership
        { property-id: property-id-validated, investor: tx-sender }
        {
          tokens-owned: tokens-to-purchase,
          investment-amount: investment-amount,
          purchase-date: stacks-block-height,
          dividend-earned: u0,
          voting-power: tokens-to-purchase
        }
      )
    )
    
    (var-set next-investment-id (+ investment-id u1))
    (ok investment-id)
  )
)

;; Query Functions
(define-read-only (get-property-details (property-id uint))
  (map-get? property-listings { property-id: property-id })
)

(define-read-only (get-token-ownership (property-id uint) (investor principal))
  (map-get? token-ownership { property-id: property-id, investor: investor })
)

(define-read-only (calculate-ownership-percentage (property-id uint) (investor principal))
  (match (map-get? token-ownership { property-id: property-id, investor: investor })
    ownership-data
      (match (map-get? property-listings { property-id: property-id })
        property-data
          (some (/ (* (get tokens-owned ownership-data) u10000) (get token-supply property-data)))
        none
      )
    none
  )
)

(define-read-only (get-investment-details (investment-id uint))
  (map-get? property-investments { investment-id: investment-id })
)
