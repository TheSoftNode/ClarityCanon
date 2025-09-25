
;; title: Clarity Canon - Smart Contract Registry
;; version: 1.0.0
;; summary: A registry for Clarity smart contracts with licensing and provenance tracking
;; description: Enables developers to register contracts with licensing terms and deploy with automatic fee distribution

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_TITLE_LENGTH u100)
(define-constant MAX_DESCRIPTION_LENGTH u500)
(define-constant MAX_LICENSE_TERMS_LENGTH u200)
(define-constant MIN_REGISTRATION_FEE u1000000) ;; 1 STX in micro-STX

;; error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_CONTRACT_NOT_FOUND (err u101))
(define-constant ERR_INVALID_TITLE_LENGTH (err u102))
(define-constant ERR_INVALID_DESCRIPTION_LENGTH (err u103))
(define-constant ERR_INVALID_LICENSE_TERMS (err u104))
(define-constant ERR_INSUFFICIENT_FEE (err u105))
(define-constant ERR_CONTRACT_ALREADY_EXISTS (err u106))
(define-constant ERR_INVALID_LICENSE_TYPE (err u107))
(define-constant ERR_DEPLOYMENT_FAILED (err u108))
(define-constant ERR_INVALID_ROYALTY_PERCENTAGE (err u109))

;; license types
(define-constant LICENSE_FREE u0)
(define-constant LICENSE_ONE_TIME u1)
(define-constant LICENSE_ROYALTY u2)

;; data vars
(define-data-var next-contract-id uint u1)
(define-data-var next-deployment-id uint u1)
(define-data-var registry-fee uint MIN_REGISTRATION_FEE)

;; data maps
(define-map contracts
  uint
  {
    author: principal,
    code-hash: (buff 32),
    title: (string-ascii 100),
    description: (string-ascii 500),
    license-type: uint,
    license-fee: uint,
    royalty-percentage: uint,
    payment-address: principal,
    created-at: uint,
    total-deployments: uint,
    total-earnings: uint
  }
)

(define-map contract-hash-to-id (buff 32) uint)
(define-map author-contracts principal (list 100 uint))

(define-map deployments
  uint
  {
    contract-id: uint,
    deployer: principal,
    deployed-address: principal,
    fee-paid: uint,
    deployed-at: uint
  }
)

(define-map deployment-count principal uint)

;; public functions

(define-public (register-contract 
    (code-hash (buff 32))
    (title (string-ascii 100))
    (description (string-ascii 500))
    (license-type uint)
    (license-fee uint)
    (royalty-percentage uint)
    (payment-address principal)
  )
  (let (
    (contract-id (var-get next-contract-id))
    (current-fee (var-get registry-fee))
  )
    ;; validate inputs
    (asserts! (> (len title) u0) ERR_INVALID_TITLE_LENGTH)
    (asserts! (<= (len title) MAX_TITLE_LENGTH) ERR_INVALID_TITLE_LENGTH)
    (asserts! (<= (len description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_DESCRIPTION_LENGTH)
    (asserts! (<= license-type LICENSE_ROYALTY) ERR_INVALID_LICENSE_TYPE)
    (asserts! (is-none (map-get? contract-hash-to-id code-hash)) ERR_CONTRACT_ALREADY_EXISTS)
    
    ;; validate royalty percentage if royalty license
    (if (is-eq license-type LICENSE_ROYALTY)
      (asserts! (<= royalty-percentage u10000) ERR_INVALID_ROYALTY_PERCENTAGE) ;; max 100%
      true
    )
    
    ;; collect registration fee
    (try! (stx-transfer? current-fee tx-sender CONTRACT_OWNER))
    
    ;; store contract data
    (map-set contracts contract-id {
      author: tx-sender,
      code-hash: code-hash,
      title: title,
      description: description,
      license-type: license-type,
      license-fee: license-fee,
      royalty-percentage: royalty-percentage,
      payment-address: payment-address,
      created-at: stacks-block-height,
      total-deployments: u0,
      total-earnings: u0
    })
    
    ;; update mappings
    (map-set contract-hash-to-id code-hash contract-id)
    (map-set author-contracts 
      tx-sender 
      (unwrap! (as-max-len? 
        (append (default-to (list) (map-get? author-contracts tx-sender)) contract-id) 
        u100) 
        ERR_INVALID_LICENSE_TERMS
      )
    )
    
    ;; increment contract ID
    (var-set next-contract-id (+ contract-id u1))
    
    ;; emit event and return
    (print {
      event: "contract-registered",
      contract-id: contract-id,
      author: tx-sender,
      code-hash: code-hash,
      title: title
    })
    (ok contract-id)
  )
)

(define-public (update-contract-metadata 
    (contract-id uint)
    (title (string-ascii 100))
    (description (string-ascii 500))
  )
  (let (
    (contract-data (unwrap! (map-get? contracts contract-id) ERR_CONTRACT_NOT_FOUND))
  )
    ;; only author can update
    (asserts! (is-eq tx-sender (get author contract-data)) ERR_UNAUTHORIZED)
    
    ;; validate inputs
    (asserts! (> (len title) u0) ERR_INVALID_TITLE_LENGTH)
    (asserts! (<= (len title) MAX_TITLE_LENGTH) ERR_INVALID_TITLE_LENGTH)
    (asserts! (<= (len description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_DESCRIPTION_LENGTH)
    
    ;; update contract
    (map-set contracts contract-id 
      (merge contract-data {
        title: title,
        description: description
      })
    )
    
    (print {
      event: "contract-updated",
      contract-id: contract-id,
      title: title
    })
    (ok true)
  )
)

(define-public (update-registry-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set registry-fee new-fee)
    (ok true)
  )
)

(define-public (deploy-from-canon 
    (contract-id uint)
    (deployed-address principal)
  )
  (let (
    (contract-data (unwrap! (map-get? contracts contract-id) ERR_CONTRACT_NOT_FOUND))
    (deployment-id (var-get next-deployment-id))
    (license-fee (get license-fee contract-data))
    (license-type (get license-type contract-data))
    (payment-address (get payment-address contract-data))
    (current-deployments (get total-deployments contract-data))
    (current-earnings (get total-earnings contract-data))
  )
    ;; validate license and collect fee
    (if (is-eq license-type LICENSE_FREE)
      true
      (if (is-eq license-type LICENSE_ONE_TIME)
        (begin
          (asserts! (> license-fee u0) ERR_INSUFFICIENT_FEE)
          (try! (stx-transfer? license-fee tx-sender payment-address))
          true
        )
        ;; for royalty licenses, no upfront fee but record deployment
        true
      )
    )
    
    ;; record deployment
    (map-set deployments deployment-id {
      contract-id: contract-id,
      deployer: tx-sender,
      deployed-address: deployed-address,
      fee-paid: (if (is-eq license-type LICENSE_ONE_TIME) license-fee u0),
      deployed-at: stacks-block-height
    })
    
    ;; update contract stats
    (map-set contracts contract-id 
      (merge contract-data {
        total-deployments: (+ current-deployments u1),
        total-earnings: (+ current-earnings (if (is-eq license-type LICENSE_ONE_TIME) license-fee u0))
      })
    )
    
    ;; update deployer count
    (map-set deployment-count tx-sender 
      (+ (default-to u0 (map-get? deployment-count tx-sender)) u1)
    )
    
    ;; increment deployment ID
    (var-set next-deployment-id (+ deployment-id u1))
    
    ;; emit event
    (print {
      event: "contract-deployed",
      deployment-id: deployment-id,
      contract-id: contract-id,
      deployer: tx-sender,
      deployed-address: deployed-address,
      fee-paid: (if (is-eq license-type LICENSE_ONE_TIME) license-fee u0)
    })
    
    (ok deployment-id)
  )
)

(define-public (pay-royalty 
    (contract-id uint) 
    (amount uint)
  )
  (let (
    (contract-data (unwrap! (map-get? contracts contract-id) ERR_CONTRACT_NOT_FOUND))
    (license-type (get license-type contract-data))
    (royalty-percentage (get royalty-percentage contract-data))
    (payment-address (get payment-address contract-data))
    (current-earnings (get total-earnings contract-data))
  )
    ;; only for royalty contracts
    (asserts! (is-eq license-type LICENSE_ROYALTY) ERR_INVALID_LICENSE_TYPE)
    (asserts! (> royalty-percentage u0) ERR_INVALID_ROYALTY_PERCENTAGE)
    
    ;; calculate royalty amount (basis points: 10000 = 100%)
    (let (
      (royalty-amount (/ (* amount royalty-percentage) u10000))
    )
      ;; transfer royalty
      (try! (stx-transfer? royalty-amount tx-sender payment-address))
      
      ;; update earnings
      (map-set contracts contract-id 
        (merge contract-data {
          total-earnings: (+ current-earnings royalty-amount)
        })
      )
      
      ;; emit event
      (print {
        event: "royalty-paid",
        contract-id: contract-id,
        payer: tx-sender,
        amount: amount,
        royalty-amount: royalty-amount
      })
      
      (ok royalty-amount)
    )
  )
)

(define-public (withdraw-earnings (contract-id uint))
  (let (
    (contract-data (unwrap! (map-get? contracts contract-id) ERR_CONTRACT_NOT_FOUND))
    (author (get author contract-data))
  )
    ;; only author can withdraw (this is a placeholder - in practice, 
    ;; earnings are paid directly to payment-address)
    (asserts! (is-eq tx-sender author) ERR_UNAUTHORIZED)
    
    (print {
      event: "earnings-check",
      contract-id: contract-id,
      total-earnings: (get total-earnings contract-data)
    })
    
    (ok (get total-earnings contract-data))
  )
)

;; read only functions

(define-read-only (get-contract-details (contract-id uint))
  (map-get? contracts contract-id)
)

(define-read-only (get-contract-by-hash (code-hash (buff 32)))
  (match (map-get? contract-hash-to-id code-hash)
    contract-id (map-get? contracts contract-id)
    none
  )
)

(define-read-only (get-author-contracts (author principal))
  (default-to (list) (map-get? author-contracts author))
)

(define-read-only (get-next-contract-id)
  (var-get next-contract-id)
)

(define-read-only (get-registry-fee)
  (var-get registry-fee)
)

(define-read-only (get-deployment-details (deployment-id uint))
  (map-get? deployments deployment-id)
)

(define-read-only (get-deployment-count (deployer principal))
  (default-to u0 (map-get? deployment-count deployer))
)

(define-read-only (get-next-deployment-id)
  (var-get next-deployment-id)
)

(define-read-only (calculate-royalty (contract-id uint) (amount uint))
  (match (map-get? contracts contract-id)
    contract-data 
      (let (
        (license-type (get license-type contract-data))
        (royalty-percentage (get royalty-percentage contract-data))
      )
        (if (is-eq license-type LICENSE_ROYALTY)
          (some (/ (* amount royalty-percentage) u10000))
          none
        )
      )
    none
  )
)

(define-read-only (get-contract-stats (contract-id uint))
  (match (map-get? contracts contract-id)
    contract-data 
      (some {
        total-deployments: (get total-deployments contract-data),
        total-earnings: (get total-earnings contract-data),
        license-type: (get license-type contract-data),
        license-fee: (get license-fee contract-data),
        royalty-percentage: (get royalty-percentage contract-data)
      })
    none
  )
)

;; private functions

(define-private (validate-license-params (license-type uint) (license-fee uint) (royalty-percentage uint))
  (if (is-eq license-type LICENSE_FREE)
    (and (is-eq license-fee u0) (is-eq royalty-percentage u0))
    (if (is-eq license-type LICENSE_ONE_TIME)
      (and (> license-fee u0) (is-eq royalty-percentage u0))
      (if (is-eq license-type LICENSE_ROYALTY)
        (and (> royalty-percentage u0) (<= royalty-percentage u10000))
        false
      )
    )
  )
)

