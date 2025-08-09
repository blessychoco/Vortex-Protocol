;; Vortex Protocol
;; A decentralized digital asset management and achievement verification platform
;; Built for enterprise gaming and metaverse applications

;; ===== CONSTANTS AND ERROR HANDLING =====
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-RESOURCE-EXISTS (err u101))
(define-constant ERR-INVALID-PARAMETERS (err u102))
(define-constant ERR-RESOURCE-NOT-FOUND (err u103))
(define-constant ERR-METRIC-OVERFLOW (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-TRANSFER-FAILED (err u106))
(define-constant ERR-MINT-LIMIT-EXCEEDED (err u107))

;; Protocol constants
(define-constant MAX-ASSET-ID u50000)
(define-constant MAX-ENERGY-LEVEL u10)
(define-constant MAX-RESONANCE-VALUE u1000)
(define-constant MAX-PERFORMANCE-INDEX u5000)
(define-constant REWARD-AMPLIFIER u25)
(define-constant MAX-REWARD-PER-MILESTONE u125000)
(define-constant GENESIS-PROTOCOL-SUPPLY u10000000)

;; ===== GOVERNANCE AND ACCESS CONTROL =====
(define-data-var vortex-administrator principal tx-sender)
(define-data-var protocol-operational bool true)
(define-data-var total-quantum-assets uint u0)
(define-data-var global-milestone-count uint u0)

;; ===== TOKEN DEFINITIONS =====
(define-fungible-token vortex-token)
(define-non-fungible-token quantum-asset { asset-id: uint })

;; ===== DATA STRUCTURES =====
(define-map quantum-registry
    { asset-id: uint }
    {
        designation: (string-ascii 64),
        energy-level: uint,
        resonance-factor: uint,
        current-guardian: principal,
        genesis-timestamp: uint,
        last-transition-timestamp: uint
    }
)

(define-map operator-dynamics
    { operator: principal }
    {
        validated-milestones: uint,
        total-performance-index: uint,
        latest-milestone-id: uint,
        accumulated-rewards: uint,
        activation-timestamp: uint
    }
)

(define-map operator-token-vaults
    { operator: principal }
    { token-reserves: uint }
)

(define-map quantum-transition-ledger
    { asset-id: uint, sequence: uint }
    {
        previous-guardian: principal,
        new-guardian: principal,
        transition-timestamp: uint
    }
)

(define-map milestone-validation-registry
    { milestone-id: uint }
    {
        operator: principal,
        performance-index: uint,
        validation-timestamp: uint,
        reward-allocation: uint
    }
)

;; ===== PRIVATE HELPER FUNCTIONS =====

;; Data validation functions
(define-private (validate-asset-id (asset-id uint))
    (and 
        (>= asset-id u1)
        (<= asset-id MAX-ASSET-ID)
    )
)

(define-private (validate-energy-level (energy-level uint))
    (and 
        (>= energy-level u1)
        (<= energy-level MAX-ENERGY-LEVEL)
    )
)

(define-private (validate-resonance-factor (resonance-factor uint))
    (and 
        (>= resonance-factor u1)
        (<= resonance-factor MAX-RESONANCE-VALUE)
    )
)

(define-private (validate-performance-index (performance-index uint))
    (and 
        (>= performance-index u1)
        (<= performance-index MAX-PERFORMANCE-INDEX)
    )
)

(define-private (is-vortex-administrator)
    (is-eq tx-sender (var-get vortex-administrator))
)

(define-private (is-protocol-operational)
    (var-get protocol-operational)
)

;; Mint reward tokens to operator
(define-private (mint-operator-reward (operator principal) (amount uint))
    (begin
        (try! (ft-mint? vortex-token amount operator))
        (ok true)
    )
)

;; ===== CORE PROTOCOL FUNCTIONS =====

;; Mint new quantum asset with enhanced metadata
(define-public (mint-quantum-asset 
    (asset-id uint) 
    (designation (string-ascii 64)) 
    (energy-level uint) 
    (resonance-factor uint))
    (let ((current-timestamp (unwrap-panic (get-block-info? time (- block-height u1)))))
        (begin
            ;; Access control validation
            (asserts! (is-vortex-administrator) ERR-UNAUTHORIZED)
            (asserts! (is-protocol-operational) ERR-UNAUTHORIZED)
            
            ;; Parameter validation
            (asserts! (validate-asset-id asset-id) ERR-INVALID-PARAMETERS)
            (asserts! (validate-energy-level energy-level) ERR-INVALID-PARAMETERS)
            (asserts! (validate-resonance-factor resonance-factor) ERR-INVALID-PARAMETERS)
            
            ;; Uniqueness check
            (asserts! (is-none (map-get? quantum-registry { asset-id: asset-id })) ERR-RESOURCE-EXISTS)
            
            ;; Execute NFT minting
            (try! (nft-mint? quantum-asset { asset-id: asset-id } tx-sender))
            
            ;; Register asset metadata
            (map-set quantum-registry
                { asset-id: asset-id }
                {
                    designation: designation,
                    energy-level: energy-level,
                    resonance-factor: resonance-factor,
                    current-guardian: tx-sender,
                    genesis-timestamp: current-timestamp,
                    last-transition-timestamp: current-timestamp
                }
            )
            
            ;; Update global counters
            (var-set total-quantum-assets (+ (var-get total-quantum-assets) u1))
            
            (ok true)
        )
    )
)

;; Validate and record operator milestone with rewards
(define-public (validate-milestone (milestone-id uint) (performance-index uint))
    (let (
        (current-dynamics (default-to 
            { 
                validated-milestones: u0, 
                total-performance-index: u0, 
                latest-milestone-id: u0,
                accumulated-rewards: u0,
                activation-timestamp: (unwrap-panic (get-block-info? time (- block-height u1)))
            }
            (map-get? operator-dynamics { operator: tx-sender })))
        (current-timestamp (unwrap-panic (get-block-info? time (- block-height u1))))
    )
        (begin
            ;; Protocol state validation
            (asserts! (is-protocol-operational) ERR-UNAUTHORIZED)
            
            ;; Performance index validation
            (asserts! (validate-performance-index performance-index) ERR-INVALID-PARAMETERS)
            
            ;; Calculate dynamic reward based on performance and energy level
            (let ((calculated-reward (* performance-index REWARD-AMPLIFIER)))
                (begin
                    ;; Prevent reward overflow
                    (asserts! (<= calculated-reward MAX-REWARD-PER-MILESTONE) ERR-METRIC-OVERFLOW)
                    
                    ;; Update operator dynamics
                    (map-set operator-dynamics
                        { operator: tx-sender }
                        {
                            validated-milestones: (+ (get validated-milestones current-dynamics) u1),
                            total-performance-index: (+ (get total-performance-index current-dynamics) performance-index),
                            latest-milestone-id: milestone-id,
                            accumulated-rewards: (+ (get accumulated-rewards current-dynamics) calculated-reward),
                            activation-timestamp: (get activation-timestamp current-dynamics)
                        }
                    )
                    
                    ;; Log milestone validation
                    (map-set milestone-validation-registry
                        { milestone-id: milestone-id }
                        {
                            operator: tx-sender,
                            performance-index: performance-index,
                            validation-timestamp: current-timestamp,
                            reward-allocation: calculated-reward
                        }
                    )
                    
                    ;; Mint reward tokens
                    (try! (mint-operator-reward tx-sender calculated-reward))
                    
                    ;; Update global milestone counter
                    (var-set global-milestone-count (+ (var-get global-milestone-count) u1))
                    
                    (ok calculated-reward)
                )
            )
        )
    )
)

;; Enhanced quantum asset transfer with history tracking
(define-public (transfer-quantum-asset (asset-id uint) (recipient principal))
    (let ((current-timestamp (unwrap-panic (get-block-info? time (- block-height u1)))))
        (begin
            ;; Protocol state validation
            (asserts! (is-protocol-operational) ERR-UNAUTHORIZED)
            (asserts! (validate-asset-id asset-id) ERR-INVALID-PARAMETERS)
            
            ;; Retrieve and validate asset guardianship
            (let ((asset-data (unwrap! (map-get? quantum-registry { asset-id: asset-id }) ERR-RESOURCE-NOT-FOUND)))
                (begin
                    ;; Guardianship verification
                    (asserts! (is-eq (get current-guardian asset-data) tx-sender) ERR-UNAUTHORIZED)
                    
                    ;; Execute NFT transfer
                    (try! (nft-transfer? quantum-asset { asset-id: asset-id } tx-sender recipient))
                    
                    ;; Update quantum registry with new guardian
                    (map-set quantum-registry
                        { asset-id: asset-id }
                        (merge asset-data 
                            { 
                                current-guardian: recipient,
                                last-transition-timestamp: current-timestamp
                            })
                    )
                    
                    ;; Record transition in history (simplified - using block-height as sequence)
                    (map-set quantum-transition-ledger
                        { asset-id: asset-id, sequence: block-height }
                        {
                            previous-guardian: tx-sender,
                            new-guardian: recipient,
                            transition-timestamp: current-timestamp
                        }
                    )
                    
                    (ok true)
                )
            )
        )
    )
)

;; ===== ADMINISTRATIVE FUNCTIONS =====

;; Transfer vortex administration
(define-public (transfer-vortex-administration (new-administrator principal))
    (begin
        (asserts! (is-vortex-administrator) ERR-UNAUTHORIZED)
        (var-set vortex-administrator new-administrator)
        (ok true)
    )
)

;; Emergency operational status control
(define-public (set-operational-status (operational bool))
    (begin
        (asserts! (is-vortex-administrator) ERR-UNAUTHORIZED)
        (var-set protocol-operational operational)
        (ok operational)
    )
)

;; ===== READ-ONLY QUERY FUNCTIONS =====

(define-read-only (get-operator-dynamics (operator principal))
    (map-get? operator-dynamics { operator: operator })
)

(define-read-only (get-quantum-asset-details (asset-id uint))
    (map-get? quantum-registry { asset-id: asset-id })
)

(define-read-only (get-milestone-validation (milestone-id uint))
    (map-get? milestone-validation-registry { milestone-id: milestone-id })
)

(define-read-only (get-quantum-transition-record (asset-id uint) (sequence uint))
    (map-get? quantum-transition-ledger { asset-id: asset-id, sequence: sequence })
)

(define-read-only (get-vortex-status)
    {
        administrator: (var-get vortex-administrator),
        is-operational: (is-protocol-operational),
        total-quantum-assets: (var-get total-quantum-assets),
        total-milestones: (var-get global-milestone-count)
    }
)

(define-read-only (get-vortex-balance (operator principal))
    (ft-get-balance vortex-token operator)
)

(define-read-only (get-asset-guardian (asset-id uint))
    (nft-get-owner? quantum-asset { asset-id: asset-id })
)

;; ===== VORTEX PROTOCOL INITIALIZATION =====
(begin
    ;; Initialize protocol with administrator token allocation
    (try! (ft-mint? vortex-token GENESIS-PROTOCOL-SUPPLY (var-get vortex-administrator)))
    (print "Vortex Protocol initialized successfully")
    (ok true)
)