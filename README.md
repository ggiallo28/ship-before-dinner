# Piacere

**Swipe. Match. Meet.** Hiring without the inbox: when a company and a candidate both say yes, the intro call is booked on the spot.

Live app: https://main.d1i931oyocfeie.amplifyapp.com

Built in 60 minutes at the AWS re:Invent 2026 attendee hackathon "Ship it before dinner", on a phone, and hosted on AWS Amplify. *Piacere* is Italian for "nice to meet you".

## The problem

A first conversation between a company and a candidate takes days of email: an application, a recruiter reply, three rounds of "does Thursday work?". Most of that time is spent before either side knows whether the other is interested.

## What Piacere does

- **Pick a side.** "I'm looking" shows you companies. "I'm hiring" shows you people.
- **Swipe.** Each card shows the role, a two-line pitch and the skills, with the ones you share highlighted. Right if you would take the call, left to pass. Buttons and arrow keys work too.
- **Match.** A match needs a yes from both sides and at least two skills in common.
- **Meet.** The match screen offers three times for a 20 minute intro call. Pick one and you get a calendar file (.ics) and a Google Calendar link.
- **Calls.** Every match and its time are listed in one place.

## What is real and what is a demo

The swipe deck, skill overlap, match rule, scheduling and calendar export all work. The profiles are fictional sample data, and the other side's "yes" is simulated by the two-skill rule, because there is no backend yet. Your profile and matches are stored in your browser only.

## How it is built

| Piece | What it does |
| --- | --- |
| AWS Amplify Hosting | Serves the app over HTTPS. One Amplify app, one `main` branch |
| `deploy.sh` | Bash over the Amplify API: `create-app`, `create-branch`, `create-deployment`, zip upload, `start-deployment`, wait for `SUCCEED` |
| AWS CloudShell | The only terminal used. The AWS CLI and a signed-in session are already there |
| `site/index.html` | The whole app: plain HTML, CSS and JavaScript, no framework, no build step |

## What comes next

An Amplify Gen 2 backend: Auth for the two kinds of account, Data for profiles and swipes so that a match is a real mutual yes, and a function that sends the calendar invite to both sides.

## Deploy your own

In AWS CloudShell:

```bash
git clone https://github.com/ggiallo28/ship-before-dinner.git && cd ship-before-dinner
bash deploy.sh my-piacere site
```

## Clean up

```bash
aws amplify delete-app --app-id <app-id>
```

## License

MIT
