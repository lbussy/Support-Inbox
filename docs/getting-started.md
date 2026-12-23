# Evaluate Support Inbox on a Mac

Support Inbox is for maintainers who need to triage diagnostic submissions without unpacking them. Reporters use their project's export or submission tool. This is a development build for Apple silicon. The maintainer does not distribute binaries. Each developer handles [local compilation, installation, signing, infrastructure, and credentials](release-qualification.md#developer-responsibilities).

| If you need | What works today |
|---|---|
| Review an export on one Mac | Manual import of supported legacy exports or a standard project ZIP. No cloud account required. |
| Add another producer | Follow [Receive your first encrypted support report](integrate-your-app.md) to set up the example client, your Worker, and your Dropbox App Folder. The automatic path is an offline-tested candidate pending live qualification. |
| Receive WsprryPi submissions | The [controlled beta](archive/qualification/phase-8-1-10-gate-j.md#activation-result) uses an eligible issue or a maintainer PIN. Access to the receiving folder and the matching identity is restricted. |
| Enable QRSSMac online or accept arbitrary public uploads | QRSSMac online integration is deferred. Unrestricted public intake is disabled. |

## Run a private evaluation

Allow several minutes and room for Xcode build products. The commands use Git, Bash, and the macOS sandbox-exec utility. Use a disposable local account on an unlocked Apple silicon Mac with full Xcode and its command-line tools selected. The target is macOS 14 or later. The [verification record](archive/development/phase-17-assessment.md) lists the tested versions. Quit other copies. Window capture must be available to the test process. The check brings up synthetic windows and closes them automatically.

Before going offline, obtain a clean copy of this repository, Python 3, and trusted age and age-keygen binaries on PATH. Use age 1.4.0 for the fixture generator's -pq=false option. Verify the tools independently first. Computing a local hash below only pins the selected copy. No provider account, paid service, developer certificate, personal key, or live folder is needed. A private repository may require Git access to obtain the source.

From the root of an existing local Git clone containing the evaluated commit, make a new checkout outside synchronized storage. If needed, obtain the [source repository](https://github.com/lbussy/Support-Inbox) first. A shallow clone must contain the pinned commit. Run the following in Bash. The commands use a subshell so a failure stops the evaluation without exiting your terminal.

```bash
(
set -eu
checkout=$(mktemp -d /private/tmp/support-source.XXXXXXXX)
echo "Evaluation checkout $checkout"
git clone --no-local . "$checkout"
cd "$checkout"
git checkout --detach e233a339d8262b4fee9dd35671ae53ccada9414efd4ed884062b025fd4720f1e

# Begin shared build and fixture setup
set -eu
umask 077
work=$(mktemp -d /private/tmp/support-eval.XXXXXXXX)
echo "Workspace $work"
xcodebuild -project 'App/Support Inbox.xcodeproj' -scheme 'Support Inbox' \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$work/Derived" -disableAutomaticPackageResolution \
  -skipPackageUpdates CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
app="$work/Derived/Build/Products/Debug/Support Inbox.app/Contents/MacOS/Support Inbox"
profile='(version 1)(allow default)(deny network*)'
export INBOX_TEST_AGE="$(command -v age)"
export INBOX_TEST_KEYGEN="$(command -v age-keygen)"
test -x "$INBOX_TEST_AGE" && test -x "$INBOX_TEST_KEYGEN" || exit 1
export INBOX_TEST_PIN="$(shasum -a 256 "$INBOX_TEST_AGE" | cut -d' ' -f1)"
export INBOX_TEST_KEYGEN_PIN="$(shasum -a 256 "$INBOX_TEST_KEYGEN" | cut -d' ' -f1)"
fixtures=$(sandbox-exec -p "$profile" python3 Contracts/Standard/fixtures.py)
echo "Disposable fixtures $fixtures"
export INBOX_SYNTHETIC_PAIRS="$fixtures"
# End shared build and fixture setup

sandbox-exec -p "$profile" "$app" --check-external-projects
sandbox-exec -p "$profile" "$app" --shell-check
sandbox-exec -p "$profile" swift test --disable-sandbox \
  --package-path Packages/IntakeSecurity --scratch-path "$work/security"
)
```

The unsigned build uses local packages. Network denial covers fixture creation and test execution. The harness creates Weather and Radio under a simulated parent, with the same submission filename in each. It supplies synthetic key material and approval in place of interactive Keychain use.

| Checkpoint | What to look for |
|---|---|
| Build | BUILD SUCCEEDED |
| Receipt and ciphertext arrive in opposite orders | Only complete pairs appear. Look for “Two standard projects, lock, detached source, and private restore passed”. |
| Review | “Shell checks passed”. Open only the generated window screenshots in the printed Captures directory. Compare external.png with external-detail.png and external-history.png. |
| Security suite | Confirm independentPairs ran all 12 cases, stagedChangesAndRollback and offlineRestoreAndPinnedRevision passed, and the test command succeeded. |

In the inbox, select the project and search for the submission UUID. The sample search uses the prefix `27dc4ace`. A pending entry means the app recorded a delivery. Select **Open Case…** with Command–Return to see the recorded outcome. **Decrypt…** requests approval for a fresh inspection. Cancel if the project or receipt is unexpected. A matched inventory describes the listed bytes only. In the sample, Weather shows **Ready for review** and **Inventory · Matched** after inspection. Compare the case number in the detail and history views. Use the built-in checks and bounded previews where available. Never extract, run, Quick Look, or hand off archive members. Keep blocked evidence isolated. Even a resolved case remains untrusted.

## Try the controls with disposable files

This optional exercise needs an isolated test installation. The automated checkout above does not configure your installed app. Use the printed fixtures directory for weather.zip, radio.zip, and the matching project subdirectories. Keep the private identity files outside the watched tree. For interactive encrypted review use a signed build with the correct Keychain group. The unsigned walkthrough does not establish those permissions.

Follow [Onboard and review](development/phase-16-offline.md#onboard-and-review) for the exact controls, including key enrollment, manual ZIP import, folder monitoring, and revision recovery. Use **Settings → Projects → Choose Parent…** with an empty private local directory to simulate Dropbox. Discovery does not grant monitoring access. For actual synchronization keep the parent available offline in Dropbox desktop. Anyone with parent access may see multiple projects. Never share the parent with reporters. Confirm each child's permissions separately and use separate trees where necessary.

Start with no JSON. Later, try the [Weather revision 2 definition](../Contracts/Standard/weather.json) under Configuration and an optional static PNG under Branding. Review the source and digest before applying. **Reload Definitions** reads local Projects proposals, not the synchronized folder. If validation fails, leave the active revision intact, correct the named proposal, and retry using a synthetic ZIP. A rollback changes future work. Existing cases retain their original revision. See [backup and recovery](data-model.md#standard-project-recovery) before replacing a store.

## Troubleshooting and cleanup

- If Xcode cannot find the SDK, check xcode-select -p and xcodebuild -version. Select full Xcode before retrying. If sandbox-exec is unavailable, stop. Keep the network boundary intact.
- If generation fails, check both executable paths and the age version. A missing fixture variable can skip encrypted coverage. Rerun the whole block with fresh inputs.
- If the window check times out or fails during a window transition, quit competing instances, unlock the desktop, and check window capture access. Run one check at a time. If it fails again, report the failed assertion. A missing inbox-ui directory can indicate that the generated fixture environment was omitted. If a file is missing, restore the original matching receipt and folder access. Do not rename mismatched evidence or bypass approval.
- After reviewing the results, remove only this run's printed Evaluation checkout, Workspace, Disposable fixtures, and Captures directories. In Finder use Go → Go to Folder to locate each exact path. Fixture identities are private even though disposable. On failure, inspect only directories attributable to that run. Never delete a live store. For the optional exercise pause monitoring, revoke only the disposable project keys, and discard the isolated account or test store.

## Before live use

Running a clone grants no service access. WsprryPi reporters can use one submission per eligible open issue or a one-time PIN for follow-up or private contact. The issue allowance is consumed when the grant is issued, even if delivery fails. Reopening an issue does not reset it. [Direct upload links](decisions/ADR-027.md) cannot enforce a hard byte ceiling before storage. Preserve local export if admission fails. The maintainer needs authorized access to the synchronized Incoming folder, pinned tools and the correct private identity. The Mac reads local files without a Dropbox API login. [PIN operations](invitations.md) contact the service. Hosting a separate deployment requires its own provider accounts, service configuration, access controls, and authorization. The project targets zero additional recurring infrastructure cost within free allowances. Storage, bandwidth, hardware, and account limits remain the operator's responsibility.

Obtain consent before collection. Receipts and filenames can reveal metadata even when payloads are encrypted. Restrict access to synced folders, screenshots, histories, and backups. Agree on retention and deletion with the reporter. Local archiving does not erase remote copies. Follow the [live inbox procedure](development.md#use-the-wsprrypi-inbox) and [maintenance guide](maintenance.md).

For help, use [repository issues](https://github.com/lbussy/Support-Inbox/issues) with the source revision, tool versions, failed checkpoint, and a sanitized synthetic reproduction. Keep reports, logs, identifiers, and credentials private. Follow [security reporting](../SECURITY.md) for vulnerabilities.
