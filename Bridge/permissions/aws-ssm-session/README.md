# aws-ssm-session

A recorded Linux shell or Windows PowerShell session on an EC2 instance through AWS Systems
Manager Session Manager and Britive Bridge. Nothing is created on the instance and no inbound
SSH or RDP port is needed.

`bsh checkout aws-ssm --method session` names the instance and registers the Bridge checkout.
Bridge opens the Session Manager session with its own AWS credentials, so the user holds no AWS
credential. The control is the Bridge checkout: check-in deletes it and ends the session.

Journeys: <https://learn.britive.com/integrations/compute/linux/session-manager-through-bridge/> (Linux),
<https://learn.britive.com/integrations/compute/windows/session-manager-through-bridge/> (Windows)

## Requirements

- Bridge 4.0.0 or later with `aws_ssm.native.enabled` and/or `aws_ssm.browser.enabled` (beta).
- The session worker's AWS identity may start sessions on the instances (see the Bridge AWS SSM reference).
- The instance is online in SSM.

## Permission variables

| Variable | Value | Notes |
| --- | --- | --- |
| `BSH_USER_EMAIL` | `user.email` | |
| `BSH_TRANSACTION_ID` | `profile.transactionId` | Checkout and check-in. |
| `BSH_SESSION_DURATION` | `profile.timeout` | |
| `BSH_LOG_LEVEL` | `error` | |
| `BSH_BRIDGE_RECORD_SESSION` | `true` | |
| `BSH_BROWSER_ENABLED` / `BSH_NATIVE_ENABLED` | `true` | Native access uses the SSH listener. |
| `BSH_NATIVE_AUTH` / `BSH_BRIDGE_AUTH_PASSWORD` | `bridge_credentials` / `user.bridge_password` | |
| `BSH_BRIDGE_USER_PUBLIC_KEY` | `user.bridge_ssh_key` | Optional key login for native clients. |
| `BSH_BRIDGE_NATIVE_PORT` | the SSH listener port | |
| `BSH_TARGET_HOST` | `resource.<name attribute>` | A logical name users see in Bridge, not an address. |
| `BSH_USERNAME` | `resource.<os user attribute>` | `ssm-user` selects Windows PowerShell; on Linux, an existing non-root account. |
| `BSH_AWS_SSM_INSTANCE_ARN` | `resource.<arn attribute>` | Pins one instance. |
| `BSH_AWS_SSM_INSTANCE_TAGS`, `BSH_AWS_SSM_ACCOUNT_ID`, `BSH_AWS_SSM_REGION`, `BSH_AWS_SSM_MULTIPLE_MATCHES` | resource attributes | Select an instance by tags instead of the ARN. |
| `BSH_AWS_SSM_DOCUMENT_NAME` | `resource.<document attribute>` | Session document; the regional default when empty. |

## Tested with

Bridge 4.0.0 (cluster mode) and bsh 0.3.1 against a Linux and a Windows Server 2022 instance:
checkout, browser session, check-in.
