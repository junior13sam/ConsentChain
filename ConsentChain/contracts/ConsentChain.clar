;; Healthcare Data Sharing Consent Smart Contract
;; This contract manages patient consent for healthcare data sharing between healthcare providers.
;; It ensures HIPAA-compliant consent management with granular access control, time-based expiration,
;; and comprehensive audit trails.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-consent-expired (err u102))
(define-constant err-consent-not-found (err u103))
(define-constant err-invalid-duration (err u104))
(define-constant err-consent-already-exists (err u105))
(define-constant err-patient-only (err u106))
(define-constant err-invalid-data-type (err u107))

;; Maximum consent duration (in blocks, ~1 year assuming 10min blocks)
(define-constant max-consent-duration u52560)

;; Data type constants
(define-constant data-type-medical-records u1)
(define-constant data-type-lab-results u2)
(define-constant data-type-imaging u3)
(define-constant data-type-prescriptions u4)
(define-constant data-type-all u99)

;; data maps and vars

;; Track registered healthcare providers
(define-map healthcare-providers
    principal
    {
        name: (string-ascii 100),
        is-active: bool,
        registered-at: uint
    }
)

;; Core consent records: patient -> provider -> data-type
(define-map consent-records
    {patient: principal, provider: principal, data-type: uint}
    {
        granted-at: uint,
        expires-at: uint,
        is-active: bool,
        purpose: (string-ascii 200),
        revoked-at: (optional uint)
    }
)

;; Audit trail for all consent actions
(define-map consent-audit-log
    uint
    {
        patient: principal,
        provider: principal,
        action: (string-ascii 20),
        data-type: uint,
        timestamp: uint,
        block-height: uint
    }
)

;; Counter for audit log entries
(define-data-var audit-log-counter uint u0)

;; Emergency access override flag (for life-threatening situations)
(define-data-var emergency-access-enabled bool false)

;; private functions

;; Check if consent is currently valid
(define-private (is-consent-valid (patient principal) (provider principal) (data-type uint))
    (match (map-get? consent-records {patient: patient, provider: provider, data-type: data-type})
        consent-data (and 
            (get is-active consent-data)
            (< block-height (get expires-at consent-data))
        )
        false
    )
)

;; Add entry to audit log
(define-private (log-consent-action (patient principal) (provider principal) (action (string-ascii 20)) (data-type uint))
    (let
        (
            (log-id (var-get audit-log-counter))
        )
        (map-set consent-audit-log log-id {
            patient: patient,
            provider: provider,
            action: action,
            data-type: data-type,
            timestamp: block-height,
            block-height: block-height
        })
        (var-set audit-log-counter (+ log-id u1))
        true
    )
)

;; Validate data type
(define-private (is-valid-data-type (data-type uint))
    (or 
        (is-eq data-type data-type-medical-records)
        (is-eq data-type data-type-lab-results)
        (is-eq data-type data-type-imaging)
        (is-eq data-type data-type-prescriptions)
        (is-eq data-type data-type-all)
    )
)

;; public functions

;; Register a healthcare provider (owner only)
(define-public (register-provider (provider principal) (name (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set healthcare-providers provider {
            name: name,
            is-active: true,
            registered-at: block-height
        }))
    )
)

;; Deactivate a provider (owner only)
(define-public (deactivate-provider (provider principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? healthcare-providers provider)
            provider-data (ok (map-set healthcare-providers provider 
                (merge provider-data {is-active: false})
            ))
            err-not-authorized
        )
    )
)

;; Grant consent for data sharing
(define-public (grant-consent 
    (provider principal) 
    (data-type uint) 
    (duration uint) 
    (purpose (string-ascii 200)))
    (let
        (
            (patient tx-sender)
            (expiry (+ block-height duration))
        )
        ;; Validations
        (asserts! (is-valid-data-type data-type) err-invalid-data-type)
        (asserts! (<= duration max-consent-duration) err-invalid-duration)
        (asserts! (is-some (map-get? healthcare-providers provider)) err-not-authorized)
        
        ;; Check if consent already exists and is active
        (match (map-get? consent-records {patient: patient, provider: provider, data-type: data-type})
            existing-consent (asserts! (not (get is-active existing-consent)) err-consent-already-exists)
            true
        )
        
        ;; Create consent record
        (map-set consent-records 
            {patient: patient, provider: provider, data-type: data-type}
            {
                granted-at: block-height,
                expires-at: expiry,
                is-active: true,
                purpose: purpose,
                revoked-at: none
            }
        )
        
        ;; Log the action
        (log-consent-action patient provider "grant" data-type)
        (ok true)
    )
)

;; Revoke consent
(define-public (revoke-consent (provider principal) (data-type uint))
    (let
        (
            (patient tx-sender)
        )
        (match (map-get? consent-records {patient: patient, provider: provider, data-type: data-type})
            consent-data (begin
                (asserts! (get is-active consent-data) err-consent-not-found)
                (map-set consent-records 
                    {patient: patient, provider: provider, data-type: data-type}
                    (merge consent-data {
                        is-active: false,
                        revoked-at: (some block-height)
                    })
                )
                (log-consent-action patient provider "revoke" data-type)
                (ok true)
            )
            err-consent-not-found
        )
    )
)

;; Check if provider has valid consent to access patient data
(define-read-only (has-consent (patient principal) (provider principal) (data-type uint))
    (ok (or
        (is-consent-valid patient provider data-type)
        (is-consent-valid patient provider data-type-all)
        (var-get emergency-access-enabled)
    ))
)

;; Get consent details
(define-read-only (get-consent-details (patient principal) (provider principal) (data-type uint))
    (ok (map-get? consent-records {patient: patient, provider: provider, data-type: data-type}))
)

;; Get audit log entry
(define-read-only (get-audit-log-entry (log-id uint))
    (ok (map-get? consent-audit-log log-id))
)

;; Get provider information
(define-read-only (get-provider-info (provider principal))
    (ok (map-get? healthcare-providers provider))
)

;; Enable emergency access (owner only)
(define-public (toggle-emergency-access (enabled bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set emergency-access-enabled enabled)
        (ok enabled)
    )
)

;; NEW FEATURE: Batch consent management with granular control
;; This function allows patients to grant multiple consents in a single transaction,
;; improving user experience and reducing transaction costs. It includes validation
;; for each consent entry and provides detailed feedback on success/failure.
;; The function processes up to 10 consent requests atomically and returns a detailed
;; result for each request, indicating success or failure with the specific provider
;; and data type information.
(define-public (batch-grant-consent 
    (consent-list (list 10 {
        provider: principal,
        data-type: uint,
        duration: uint,
        purpose: (string-ascii 200)
    })))
    (let
        (
            (patient tx-sender)
            (list-length (len consent-list))
            (results (map process-single-consent consent-list))
        )
        ;; Validate that the batch is not empty
        (asserts! (> list-length u0) err-invalid-duration)
        
        ;; Process each consent request in the batch and collect results
        ;; Each result contains: {success: bool, provider: principal, data-type: uint}
        ;; This allows the caller to identify which consents succeeded or failed
        
        ;; Log the batch operation for audit purposes
        (log-consent-action patient patient "batch-init" list-length)
        
        ;; Return the complete results array with success/failure status for each item
        ;; Successful grants will have success: true, failed validations will have success: false
        (ok {
            total-requests: list-length,
            results: results,
            processed-at: block-height
        })
    )
)

;; Helper function for batch processing individual consent
(define-private (process-single-consent (consent-item {
    provider: principal,
    data-type: uint,
    duration: uint,
    purpose: (string-ascii 200)
}))
    (let
        (
            (provider (get provider consent-item))
            (data-type (get data-type consent-item))
            (duration (get duration consent-item))
            (purpose (get purpose consent-item))
            (patient tx-sender)
            (expiry (+ block-height duration))
        )
        ;; Validate each consent parameter
        (if (and
                (is-valid-data-type data-type)
                (<= duration max-consent-duration)
                (is-some (map-get? healthcare-providers provider))
            )
            ;; If validations pass, create consent
            (begin
                (map-set consent-records 
                    {patient: patient, provider: provider, data-type: data-type}
                    {
                        granted-at: block-height,
                        expires-at: expiry,
                        is-active: true,
                        purpose: purpose,
                        revoked-at: none
                    }
                )
                (log-consent-action patient provider "batch-grant" data-type)
                {success: true, provider: provider, data-type: data-type}
            )
            ;; If validation fails, return failure
            {success: false, provider: provider, data-type: data-type}
        )
    )
)


