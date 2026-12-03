# Piacere

**Swipe. Match. Meet.** Hiring without the inbox: when a company and a candidate both say yes, the intro call is booked on the spot.

Live app: https://main.d1i931oyocfeie.amplifyapp.com

Built in 60 minutes at the AWS re:Invent 2026 attendee hackathon "Ship it before dinner", on a phone, and hosted on AWS Amplify. *Piacere* is Italian for "nice to meet you".

## The problem

A first conversation between a company and a candidate takes days of email: an application, a recruiter reply, three rounds of "does Thursday work?". Most of that time is spent before either side knows whether the other is interested.

## What Piacere does

- **Pick a side.** "I'm looking" shows you companies. "I'm hiring" shows you people.
- **Swipe.** Each card shows the role, a two-line pitch and the skills, with the ones you share highlighted. Right if you would take the call, left to pass. Buttons and arrow keys work too.
- **Match.** A match needs a yes from both sides.
- **Meet.** The match screen offers three times for a 20 minute intro call. Pick one and you get a calendar file (.ics) and a Google Calendar link.
- **Calls.** Every match and its time are listed in one place.

## Real people, plus a sample deck

Anyone who opens the app and creates a profile joins the live pool. Real participants are shown first, tagged "Here now". A match between two real people needs an actual yes from both phones, and it shows up on both within a few seconds. The contact detail you enter (email or LinkedIn) is only sent to people you matched with. "Start over" deletes your profile, swipes and matches from the server.

So the deck is never empty, fictional sample profiles follow, tagged "Sample". For those, the other side's yes is simulated: it needs two skills in common.

## How it is built

| Piece | What it does |
| --- | --- |
| AWS Amplify Hosting | Serves the app over HTTPS. One Amplify app, one `main` branch |
| `deploy.sh` | Bash over the Amplify API: `create-app`, `create-branch`, `create-deployment`, zip upload, `start-deployment`, wait for `SUCCEED` |
| AWS Lambda + function URL | `backend/handler.py`, the API: join, deck, swipe, matches, slot, leave |
| Amazon DynamoDB | One on-demand table for profiles, swipes and matches |
| `backend/setup.sh` | Creates the table, role, function and URL, then writes `site/config.json` |
| AWS CloudShell | The only terminal used. The AWS CLI and a signed-in session are already there |
| `site/index.html` | The whole front end: plain HTML, CSS and JavaScript, no framework, no build step |

If `site/config.json` is missing or the API does not answer, the app falls back to the sample deck.

## Limits

This is a one-hour build. The API is public and has no sign-in: each browser holds a random id and token for its own profile. Do not put anything in a profile that you would not put on a badge.

## What comes next

An Amplify Gen 2 backend: Auth for the two kinds of account, Data in place of the hand-rolled API, and a function that emails the calendar invite to both sides.

## Deploy your own

In AWS CloudShell:

```bash
git clone https://github.com/ggiallo28/ship-before-dinner.git && cd ship-before-dinner
bash backend/setup.sh my-piacere    # optional: real participants
bash deploy.sh my-piacere site
```

## Clean up

```bash
aws amplify delete-app --app-id <app-id>
aws lambda delete-function --function-name piacere
aws dynamodb delete-table --table-name piacere
aws iam delete-role-policy --role-name piacere-lambda-role --policy-name table-access
aws iam detach-role-policy --role-name piacere-lambda-role --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name piacere-lambda-role
```

## License

MIT
