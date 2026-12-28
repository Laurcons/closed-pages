# closed-pages

One small nginx container that shows a "this site is closed" page for any number of domains.

## Take a site down (in Coolify, no code)

1. Stop the site's app and remove its domain there.
2. Add the domain to the `closed-pages` app and redeploy.

It shows the default page. For custom text, edit `/config/sites.yaml` under the app's
persistent storage before redeploying. To bring the site back, move the domain back.

## Config

`sites.example.yaml` documents every setting. It isn't copied into the image: the container
reads `/config/sites.yaml` once, at start. If that file is missing or invalid, every domain gets
the default page and the log says why.

Unknown paths return 404 with the same page, or 503 when the site's `status` is 503.

## Develop

`./test.sh` builds the image and tests it, including under load. Needs Docker and `ab`.
