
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
;;

;; read only functions
;;

;; private functions
;;

