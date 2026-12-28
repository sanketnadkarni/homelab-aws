# org/scp-identity-center (template)

`deny-account-instance.json` is a **template** SCP intended to prevent creation of
account-scoped IAM Identity Center instances in member accounts.

## Verify before attaching

> The action name and any condition keys in the JSON are **not verified**. Check them
> against the current AWS docs (IAM Identity Center service authorization reference and
> the "account instances" documentation) before use. Test in a sandbox OU first, and
> remember SCPs do not affect the management account.

Attach with a separate, organization-admin AWS CLI profile - not the `vpn/` profile.
