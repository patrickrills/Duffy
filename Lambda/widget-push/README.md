# Widget push

A Lambda that asks Apple's push service (APNs) to reload Duffy's watch widgets. The iPhone app posts the watch's push token as `{"token": "<hex>"}`. The Lambda signs the request and sends the push. It doesn't store or log the token, and no step counts are sent.

| Response | Meaning |
|---|---|
| 204 | APNs accepted the push |
| 400 | The body didn't contain a token |
| 410 | The token no longer works |
| 502 | APNs refused the push or couldn't be reached. The log has the reason. |

## Secrets

Nothing secret belongs in this repository:

- The APNs key and its ID are kept in AWS SSM Parameter Store.
- The Lambda's address goes in `Config/WidgetPush.local.xcconfig`, which git ignores. Without that file the app never calls the Lambda.

## Deploy

Needs Node 24, the AWS CLI and the AWS SAM CLI.

```bash
aws ssm put-parameter --name /duffy/apns-key --type SecureString --value "file://$HOME/Keys/AuthKey_XXXXXXXXXX.p8"
aws ssm put-parameter --name /duffy/apns-key-id --type String --value XXXXXXXXXX
npm ci
npm run deploy:sandbox      # builds run from Xcode
npm run deploy:production   # TestFlight and the App Store
```

Each deploy prints `WidgetPushHost`. Put it in `Config/WidgetPush.local.xcconfig` as described in `Config/WidgetPush.xcconfig`.

## Test

```bash
npm test
```
