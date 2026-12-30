# What stays after an account is deleted

**Approved by the owner on 29 December 2026:** the periods below, the cases where deletion waits, cancelling unpaid bookings, and the minimum age of 18. They are business rules, not legal advice. Check them with an accountant or lawyer in Uganda before launch. The public deletion and privacy pages show the same periods.

| Record | What happens | Kept for | Set with |
|---|---|---|---|
| Name, email, phone, bio, photo, password, sign-ins, notification tokens, payout details | Erased | – | – |
| Listings, their photos and addresses | Blanked; files deleted | – | – |
| Identity and ownership documents | Deleted | – | – |
| Messages sent | Replaced by "This message was deleted." | – | – |
| Reviews written and received | Deleted | – | – |
| Unpaid bookings | Cancelled; the other person is told | – | – |
| Bookings, payments, refunds, payouts, bids | Kept under "Deleted user" | 5 years | `FINANCIAL_RETENTION_YEARS` |
| Reports: quoted content and notes | Erased after the report closes | 365 days | `CLOSED_REPORT_RETENTION_DAYS` |
| Reports: the decision | Kept without personal details | No end date | – |
| Security logs | Kept | 90 days | `security` log channel |

## When deletion waits

- The person is an administrator.
- A paid stay, refund or payout is not settled, as guest or host.
- They sell in an auction that has bids, or hold the highest bid.
- Other people still work under an organization they represent.

## Not automatic yet

- Money records are not erased after the 5 years. The first are due in 2031, so add this before then.
- Server backups hold deleted data until they expire. `deploy/backup.sh` keeps them for 30 days unless `BACKUP_DAYS` says otherwise. The upload place must delete old copies too.
- Emails and notifications already delivered to others cannot be recalled.

Files are removed by the queue. Failed removals are retried daily by `privacy:maintain`, so the scheduler and queue must run.
