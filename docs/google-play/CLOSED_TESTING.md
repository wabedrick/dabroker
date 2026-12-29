# Closed testing

For the owner, who runs the test, and anyone helping. No testers have been recruited and no testing has happened yet. Record only what real people did and said: Google asks about it.

## Does Google require it?

[Personal developer accounts created after 13 November 2023](https://support.google.com/googleplay/android-developer/answer/14151465) must run a closed test with **at least 12 testers who stay opted in for 14 days in a row** before they can apply for production. Older personal accounts are not covered, and the page does not mention organization accounts. Check what your Play Console dashboard says. Run the test even if it is optional.

- Someone who leaves before day 14 does not count. Someone who leaves and returns starts again from day 1.
- An internal test does not count. A person in the internal test must leave it before joining the closed one.
- Google can ask for more testing if there were too few testers or they hardly used the app.

**Recruit 20 to 25 people**, so that several can drop out. They need an Android phone and a Google account. Choose people like your real users: some looking for property, some owners, some hosts, in different places and with different phones. Never pay for fake testers or use accounts you control.

## Before day 1

- [ ] The live server has the new version, and `php artisan production:check` shows no `FAIL` ([DEPLOYMENT.md](DEPLOYMENT.md))
- [ ] The policy pages are approved and open to the public
- [ ] The signed bundle uses the production address ([RELEASE.md](RELEASE.md))
- [ ] The bundle was tried first in Play's internal test by 2 or 3 people
- [ ] Play Console's app setup is complete, including reviewer accounts ([REVIEWER_ACCESS.md](REVIEWER_ACCESS.md))
- [ ] A few real listings are live, and none are marked "DEMO:"
- [ ] Someone answers feedback and reports every day
- [ ] Payments are off, or in test mode with testers told so

Create the test under **Testing → Closed testing**. Add testers by email list or Google Group, and enter an email address or web page for feedback. The link for joining appears only after the test is published, which can take several hours. Start counting when the twelfth person has joined, not when you publish.

## 14-day schedule

The tasks bring people back on different days. Send one short message each morning.

| Day | Testers do | You do |
|---|---|---|
| 1 | Join, install, create an account, look around | Confirm that at least 12 have joined. Note the date |
| 2 | Search property, use filters and the map, save two listings | Check for sign-up problems |
| 3 | Search accommodation, open rooms, check dates | Sort the first bugs |
| 4 | Owners list a property with photos. Others compare two properties | Approve or refuse listings within a day |
| 5 | Message an owner; owners reply | Check that notifications arrive |
| 6 | Hosts add accommodation and rooms. Guests ask to book | Fix serious bugs |
| 7 | Rest day: use the app freely. Answer the first survey | Count testers. Release an update with fixes |
| 8 | Update the app, and check that sign-in and saved listings are still there | Regression checklist on the update |
| 9 | Hosts accept or refuse; guests cancel one booking | Read the reports queue |
| 10 | Report a listing and a message, block and unblock someone | Decide each report within the target time |
| 11 | Turn off the internet and open bookings. Try a poor connection | Collect device results |
| 12 | Reset the password. Read the policy pages from Profile | Release a second update if needed |
| 13 | Create a second account and delete it | Confirm that the deletion emails arrive |
| 14 | Answer the last survey. **Stay in the test** | Count testers again |
| 15 and later | Keep the app until you say otherwise | Apply for production |

If fewer than 12 people have 14 full days, continue until they do.

## Message to testers

> Hello! Thank you for helping to test DaBroker, an app for property and places to stay in Uganda.
>
> 1. Open this link with the Google account you gave me: [link]
> 2. Tap to become a tester, then install the app from Google Play. If it is not there yet, try again in a few hours.
> 3. Create an account. The code comes by email, so check your spam folder.
> 4. **Please stay in the test for at least 14 days, and do not uninstall the app.** If you leave early, we must start again without you.
>
> I will send a small task on most days. It takes about 5 minutes. Tell me what is confusing, not only what is broken: [email or group]
>
> This is a test. Do not send money to anyone through or because of the app. Do not enter real identity documents unless I ask you. Please do not post offensive content, even as a test. You can leave at any time and delete your account under Profile.

## What to test

| Area | Try |
|---|---|
| Account | Sign up, confirm email, sign in, reset password, edit profile and photo |
| Property | Search, filters, sorting, map, details, save, compare |
| Accommodation | Search by place and dates, rooms, house rules, reviews |
| Messages | Ask, reply, notifications |
| Bookings | Ask, accept, refuse, cancel, open without internet |
| Auctions | View, count-down; bid only from an account with an approved identity |
| Owners | Add, edit and remove a listing; photos in a chosen order; map pin; verification |
| Hosts | Rooms, prices, blocked dates, check-in time, reservations |
| Location | Allow, allow approximate, refuse, refuse for good; search by typing instead |
| Safety | Report each kind of content, block, unblock |
| Policies | Open every page under Help and policies |
| Deletion | In the app and at `/delete-account` |

## Bug report template

```text
What I was doing:
What I expected:
What happened:
Does it happen every time?
Phone model and Android version:
App version (Settings → Apps → DaBroker):
Date and time:
Wi-Fi, mobile data or no internet:
Screenshot (cover names, phone numbers and messages):
```

Give each report one level:

| Level | Meaning | Before release |
|---|---|---|
| 1 | Crash, lost data, someone else's data visible, cannot sign in | Must be fixed |
| 2 | A main task cannot be finished | Must be fixed |
| 3 | Works, but wrong or confusing | Fix or record why not |
| 4 | Looks | Optional |

## Collecting feedback

Testers cannot leave public reviews. Private feedback also appears in Play Console. Keep one table, outside Git because it names people:

`Date | Tester | Phone and Android | Feedback or bug | Level | What we did | Fixed in version`

Ask on days 7 and 14:

1. What were you trying to do, and did you manage?
2. What confused you?
3. Did anything look dishonest or unsafe?
4. How fast did it feel, from 1 to 5?
5. What is missing?
6. Would you use it to find a place, or to list one? Why?

Also look at **Android vitals** and the pre-launch report in Play Console. The app has no crash reporting of its own, so Play Console is the only place crashes appear.

## Devices

Only the first row has been used so far, and not with the newest version.

| Phone | Why | Tested by | Result |
|---|---|---|---|
| Samsung Galaxy A10s, Android 10, 2 GB, 32-bit | Slow and old | Earlier versions only | |
| Android 7 or 8 | Oldest the app accepts | | |
| Android 11 or 12 | Common | | |
| Android 13 or 14 | Asks permission for notifications | | |
| Android 15 or 16 with three navigation buttons | Pages now draw behind the buttons | | |
| Android 15 or 16 with gestures | Back gesture | | |
| Tecno, Infinix or itel | Common in Uganda; strict battery saving can stop notifications | | |
| Xiaomi or Redmi | The same | | |
| A 16 KB phone, such as a recent Pixel with the developer option on | [Google's 16 KB rule](https://developer.android.com/guide/practices/page-sizes) | | |
| Tablet or foldable | Wide layout | | |

On each: install, open cold, sign in, search, scroll a long list, upload a photo, receive a notification, turn text size to the largest, use dark theme, rotate, lose the connection.

## Regression checklist, for every update

- [ ] The automatic tests pass ([IMPLEMENTATION_REPORT.md](IMPLEMENTATION_REPORT.md) lists the commands)
- [ ] The number after `+` in `version:` is higher
- [ ] Updating over the old version keeps people signed in
- [ ] Sign up, sign in, reset password
- [ ] Search property and accommodation; open one of each
- [ ] Add a listing with a photo; staff approve it; it appears
- [ ] Send and receive a message, with a notification
- [ ] Ask for a booking; the host accepts
- [ ] Report, block, unblock
- [ ] All policy pages open
- [ ] Delete an account
- [ ] Every reviewer account still signs in

## Applying for production

In Play Console, open **Dashboard → Apply for production**. Google asks for the following. Answer from your notes, in your own words. The review usually takes up to seven days.

| Question | Where your answer comes from |
|---|---|
| How easy was it to find testers? | Your experience |
| How did testers use the app? Did they use all its features, as real users would? | The schedule, and which tasks people did |
| What feedback did you get, and how did you collect it? | The feedback table and the two surveys |
| Who is the app for? | People aged 18 and over in Uganda who look for, sell, let or host property |
| What does it give them? | [STORE_LISTING.md](STORE_LISTING.md) |
| How many installs do you expect in the first year? | Your own honest estimate |
| What did you change because of the test? | "What we did" and "Fixed in version" |
| How did you decide that it is ready? | No open level 1 or 2 bugs, and [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) complete |

If Google asks for more testing, keep the testers, act on the reason given, and apply again.
