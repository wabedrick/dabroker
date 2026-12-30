# Handling reports

For the people who moderate DaBroker. Google Play expects this to happen every day the app is available, not only that the buttons exist.

## Who and how fast

The owner chooses at least two people. Keep their names and contact details in a private note, not here: this file is public.

Each person registers in the app with their own email address, confirms it, and signs in once. The super admin then opens **Admin Dashboard → Manage Users → account menu → Promote to admin**. The person signs out and in again to see the Admin Dashboard. Nobody shares an account, so every decision shows who made it.

| Role | Covers |
|---|---|
| Main moderator | Every day |
| Backup | Days off, and appeals against the main moderator's decisions |

Suggested targets, for the owner to confirm:

| Kind of report | First look | Decision |
|---|---|---|
| Threats, sexual content, anything involving a child, fraud in progress | 4 hours | Same day |
| Fraud, harassment, inappropriate content | 24 hours | 2 days |
| Misleading, duplicate, spam, other | 2 days | 5 days |

## Steps

1. Open **Admin Dashboard → Reports** in the app, or **Admin → Reports** on the website. The oldest open report is first. New reports also send staff a notification.
2. Read the quoted content, the reporter's words and how often this person was reported before.
3. If you need time, choose **Mark as being reviewed**.
4. Decide, and write the reason. The reason is kept, and is sent to the person whose content is removed. Never name the reporter in it.

| Decision | Use when | Effect |
|---|---|---|
| Dismiss | No rule was broken | Closes the report |
| Resolve without removing | Solved another way | Closes the report |
| Remove the content | The content breaks the guidelines | Hides the listing, deletes the photo or review, or blanks the message. For a person, removes their photo and bio |
| Suspend the account | Fraud, threats, or repeated breaches | Ends their sign-ins and hides their listings |
| Remove and suspend | Both | Both |

Suspending needs the permission to manage users. Every decision is in **Moderation Logs**.

## Serious cases

- **Content that sexualizes a child:** remove and suspend at once. Do not copy or forward it. Report it to the Uganda Police and preserve only what they ask for.
- **Danger to someone's life:** contact the police first.
- **Fraud with a payment:** also check the payment in **Payouts and refunds** before money is sent.

## Deleting an account for someone

"Delete" in the staff pages only suspends and hides an account. When someone who cannot sign in asks for real deletion, the person running the server uses `account:erase` ([DEPLOYMENT.md](DEPLOYMENT.md)).

## Appeals

People write to the support email. Someone other than the first moderator answers within 7 days. To reverse a suspension, use **Manage Users**.

## Each week

- No open report is older than its target.
- Look for people with several reports.
- Look for people dismissed or suspended who came back under a new account.
