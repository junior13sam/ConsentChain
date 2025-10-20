ConsentChain 
===============

Table of Contents
-----------------

-   Introduction

-   Features

-   Contract Details

    -   Constants & Error Codes

    -   Data Structures

-   Functions

    -   Public Functions

    -   Read-Only Functions

    -   Private Functions (Internal Logic)

-   Usage Guide

    -   Provider Registration

    -   Granting Consent

    -   Checking Consent

    -   Emergency Access

    -   Batch Consent

-   Security & Compliance

-   Deployment

-   Contributing

-   License

* * * * *

Introduction
------------

The **ConsentChain** Smart Contract is a robust and highly granular system for managing patient consent for healthcare data sharing on the Stacks blockchain. Designed with **HIPAA-compliance** principles in mind, this contract provides patients with complete, auditable control over **who** (registered healthcare providers) can access **what** (specific data types) and **for how long** (time-based expiration) their sensitive medical information.

This decentralized solution replaces opaque, paper-based consent processes with a transparent, immutable, and cryptographically secure audit trail, fostering trust and streamlining interoperability in healthcare data exchange.

* * * * *

Features
--------

✨ Granular Access Control: Patients can grant consent based on specific data types (e.g., lab results, imaging, prescriptions) or for all data.

⏳ Time-Based Expiration: All consents are time-bound using block height, ensuring automatic expiration and adherence to the principle of least privilege.

🛡️ Immutable Audit Trail: Every action---granting, revoking, or system events---is logged to a permanent, unalterable audit map.

⚙️ Batch Consent Management (NEW!): Allows patients to grant multiple distinct consents in a single transaction, significantly improving user experience and reducing gas costs for comprehensive care scenarios.

🚨 Emergency Override: A contract owner-controlled flag provides a mechanism for life-saving access in extreme, time-sensitive medical situations, with immediate audit logging.

🏥 Provider Registration: Only registered and active healthcare providers, approved by the contract owner, can be granted access.

* * * * *

Contract Details
----------------

### Constants & Error Codes

The contract uses the following constants for clarity and robust error handling.

| **Constant Name** | **Value** | **Description** |
| --- | --- | --- |
| `contract-owner` | `tx-sender` | The principal who deploys the contract. |
| `max-consent-duration` | `u52560` | Max duration (in blocks) for any consent, approximately **1 year** (assuming $\approx 10$-minute block times). |
| `data-type-medical-records` | `u1` | Consent for general medical records. |
| `data-type-lab-results` | `u2` | Consent for lab and test results. |
| `data-type-imaging` | `u3` | Consent for imaging reports (e.g., X-rays, MRIs). |
| `data-type-prescriptions` | `u4` | Consent for medication and prescription history. |
| `data-type-all` | `u99` | Consent for all listed data types. |
| `err-owner-only` | `u100` | Caller is not the contract owner. |
| `err-not-authorized` | `u101` | Provider is not registered or is inactive. |
| `err-consent-expired` | `u102` | The requested consent has expired (note: currently unused, handled by `is-consent-valid`). |
| `err-consent-not-found` | `u103` | No active consent found to revoke. |
| `err-invalid-duration` | `u104` | Duration exceeds `max-consent-duration` or batch list is empty. |
| `err-consent-already-exists` | `u105` | An active consent for the given parameters already exists. |
| `err-patient-only` | `u106` | Function intended for patient (tx-sender) only (note: currently unused). |
| `err-invalid-data-type` | `u107` | The provided data type constant is not recognized. |

### Data Structures

#### `healthcare-providers` (Map)

Stores information about registered entities authorized to receive consent.

-   **Key:** `principal` (The provider's address)

-   **Value:** `{ name: (string-ascii 100), is-active: bool, registered-at: uint }`

#### `consent-records` (Map)

The core record of granted consent. The key combines patient, provider, and data type for a unique consent entry.

-   **Key:** `{ patient: principal, provider: principal, data-type: uint }`

-   **Value:** `{ granted-at: uint, expires-at: uint, is-active: bool, purpose: (string-ascii 200), revoked-at: (optional uint) }`

#### `consent-audit-log` (Map)

An immutable record of all consent actions for a comprehensive audit trail.

-   **Key:** `uint` (A sequential ID from `audit-log-counter`)

-   **Value:** `{ patient: principal, provider: principal, action: (string-ascii 20), data-type: uint, timestamp: uint, block-height: uint }`

#### `audit-log-counter` (Data Variable)

A counter to ensure unique, sequential keys for the `consent-audit-log` map.

-   **Type:** `uint` (Starts at `u0`)

#### `emergency-access-enabled` (Data Variable)

A boolean flag to globally override consent checks in emergency situations.

-   **Type:** `bool` (Defaults to `false`)

* * * * *

Functions
---------

### Public Functions

Public functions are transactional and modify the contract's state.

| **Function Name** | **Description** | **Requires** | **Return Type** |
| --- | --- | --- | --- |
| `register-provider` | Registers a new healthcare provider. | `contract-owner` | `(response bool uint)` |
| `deactivate-provider` | Sets a provider's `is-active` status to `false`. | `contract-owner` | `(response { ... } uint)` |
| `grant-consent` | Creates a new active consent record for a specific duration and purpose. | `tx-sender` must be the patient. | `(response bool uint)` |
| `revoke-consent` | Deactivates an existing active consent record and sets a `revoked-at` timestamp. | `tx-sender` must be the patient. | `(response bool uint)` |
| `toggle-emergency-access` | Globally enables or disables the consent override flag. **Use with extreme caution.** | `contract-owner` | `(response bool uint)` |
| `batch-grant-consent` | Allows the patient to grant multiple distinct consents atomically. | `tx-sender` must be the patient. | `(response { ... } uint)` |

### Read-Only Functions

Read-only functions allow querying the contract's state without a transaction.

| **Function Name** | **Description** | **Return Type** |
| --- | --- | --- |
| `has-consent` | **The critical access check.** Returns `true` if valid, unexpired consent exists for the data type, for **any** data type, or if emergency access is enabled. | `(response bool none)` |
| `get-consent-details` | Retrieves the full record of a specific consent entry. | `(response (optional { ... }) none)` |
| `get-audit-log-entry` | Retrieves a specific entry from the immutable audit log. | `(response (optional { ... }) none)` |
| `get-provider-info` | Retrieves the registration details for a healthcare provider. | `(response (optional { ... }) none)` |

### Private Functions (Internal Logic)

These helper functions are only callable from within the smart contract. They encapsulate core validation and logging logic, ensuring secure and clean state transitions.

| **Function Name** | **Description** |
| --- | --- |
| `is-consent-valid` | Checks if a specific consent record is currently **active** AND the current `block-height` has **not** passed the `expires-at` block. |
| `log-consent-action` | Increments the `audit-log-counter` and writes a new, immutable entry to the `consent-audit-log` map, recording the patient, provider, action type (e.g., "grant," "revoke"), and data type. |
| `is-valid-data-type` | Utility function to validate that the provided `data-type` `uint` corresponds to one of the predefined constants (`u1` through `u4`, or `u99`). |
| `process-single-consent` | A helper function used exclusively by `batch-grant-consent`. It takes a single consent object, performs the necessary individual validations, creates the consent record, logs the action, and returns a detailed success/failure status. |

* * * * *

Usage Guide
-----------

### Provider Registration

Only the contract owner can onboard a new provider.

Code snippet

```
(contract-call? 'SP000...consent-chain' register-provider
    'SPXYZ...ProviderA-Address'
    "St. Jude's Hospital"
)

```

### Granting Consent

A patient grants **Lab Results (`u2`)** access to **Provider A** for **1000 blocks** (~1 week).

Code snippet

```
(contract-call? 'SP000...consent-chain' grant-consent
    'SPXYZ...ProviderA-Address'
    u2
    u1000
    "Treatment for chronic condition"
)

```

### Checking Consent

A provider system calls this read-only function before accessing data.

Code snippet

```
(contract-call? 'SP000...consent-chain' has-consent
    'SP_Patient_Address'
    'SP_Provider_Address'
    u3 ;; Checking specifically for imaging access
)

```

### Emergency Access

The contract owner enables global access (e.g., in a disaster scenario).

Code snippet

```
(contract-call? 'SP000...consent-chain' toggle-emergency-access true)

```

### Batch Consent

A patient grants three distinct consents in one transaction.

Code snippet

```
(contract-call? 'SP000...consent-chain' batch-grant-consent
    (list
        {provider: 'SP_ProviderB', data-type: u1, duration: u5000, purpose: "New Patient Intake"}
        {provider: 'SP_ProviderC', data-type: u4, duration: u2000, purpose: "Prescription verification"}
        {provider: 'SP_ProviderB', data-type: u99, duration: u100, purpose: "Temporary Full Access for Surgery"}
    )
)

```

* * * * *

Security & Compliance
---------------------

The Clarity language's focus on predictability and security, combined with the immutable nature of the Stacks blockchain, provides a strong foundation for handling sensitive healthcare data consent.

-   **Decentralization:** Consent is stored on-chain, eliminating a single point of failure and central authority (outside of the initial contract owner).

-   **Revocability:** Patients retain the right to withdraw consent at any time via the `revoke-consent` function.

-   **HIPAA Principle:** The contract strictly manages granular access, adherence to the minimum necessary standard, and maintains an extensive, tamper-proof audit log, aligning with key **HIPAA Security Rule** requirements for access control and audit controls.

-   **Block-Height Time:** Using `block-height` for time-based logic ensures that consent expiration is deterministic and verifiable by all network participants.

* * * * *

Deployment
----------

This contract is written in **Clarity**. It should be deployed to the **Stacks blockchain**.

1.  **Dependencies:** Ensure you have the Stacks CLI or a suitable IDE (e.g., Clarinet) set up for development and deployment.

2.  **Compilation:** The contract is fully self-contained and does not rely on external traits or contracts.

3.  **Deployment:** Deploy the contract to the desired network (Testnet or Mainnet). The address used for deployment will automatically be assigned as the `contract-owner`.

4.  **Initial Setup:** The `contract-owner` must register all initial healthcare providers using `register-provider` before any patient consent can be granted.

* * * * *

Contributing
------------

We welcome contributions from the community to enhance the security, efficiency, and feature set of ConsentChain.

### How to Contribute

1.  **Fork** the repository (if applicable to a live GitHub version).

2.  **Create a feature branch** (`git checkout -b feature/AmazingFeature`).

3.  **Commit** your changes (`git commit -m 'Add Amazing Feature'`).

4.  **Push** to the branch (`git push origin feature/AmazingFeature`).

5.  **Open a Pull Request** against the main branch.

### Coding Standards

-   All code must be written in **Clarity**.

-   New functionality must be accompanied by comprehensive **Clarinet tests**.

-   Prioritize **read-only** functions over **public** state-changing functions whenever possible.

-   Maintain the current style: use clear function and variable names, and follow the established use of private functions (`define-private`) for internal logic.

-   New constants and error codes must be added and properly documented.

* * * * *

License
-------

This project is licensed under the **MIT License**.

```
MIT License

Copyright (c) 2025 ConsentChain Contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

```
