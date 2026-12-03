# PocketShip

**Ship a live web app on AWS Amplify from your phone. No laptop, no local setup.**

Live app: https://main.d1i931oyocfeie.amplifyapp.com

Built in 60 minutes at the AWS re:Invent 2026 attendee hackathon "Ship it before dinner", entirely from a phone: AWS CloudShell as the terminal, an AI assistant for the code, AWS Amplify Hosting for the deploy.

## The problem

Getting a first app live usually starts with a laptop, a configured CLI, access keys and a Git integration to authorize. That shuts out anyone on a phone, a tablet, a Chromebook or a locked-down work machine, and it eats the first half hour of every workshop.

## What PocketShip does

One paste in AWS CloudShell puts a static web app live on Amplify Hosting with an HTTPS URL. The live page generates the command for you.

```bash
cd ~ && rm -rf pocketship-kit && git clone --depth 1 https://github.com/ggiallo28/ship-before-dinner.git pocketship-kit
bash pocketship-kit/deploy.sh my-app path/to/folder-with-index-html
```

Run it again after a change and the same URL updates.

## How it works

`deploy.sh` is about 90 lines of Bash over the Amplify Hosting API:

1. `list-apps` finds the app by name, or `create-app` and `create-branch` make it.
2. The site folder is zipped, with a `build.json` deploy record added (time, commit, app, job, region).
3. `create-deployment` returns a one-time upload URL and the zip is sent there.
4. `start-deployment` runs, the script waits for `SUCCEED` and prints the URL.

CloudShell already has the AWS CLI and a signed-in session, so there are no keys to create and nothing to install.

```
phone browser -> AWS CloudShell -> deploy.sh -> Amplify Hosting -> https://main.<app-id>.amplifyapp.com
```

## Repo layout

| Path | What it is |
| --- | --- |
| `deploy.sh` | The reusable deploy script |
| `site/index.html` | The live PocketShip page and command generator, one file, no dependencies |

## Requirements

An AWS account and permission to use Amplify (`amplify:*` on your apps is enough). Amplify Hosting has a free tier.

## Clean up

```bash
aws amplify delete-app --app-id <app-id>
```

## License

MIT
