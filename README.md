# Kindle Drop

Kindle Drop is a small Mac app that sends EPUB books to a Kindle. You drop a book on its window, click **Send**, and it emails the book from your Gmail to your Kindle's Send to Kindle address. The app is a couple of megabytes and runs on macOS 12 or newer, on Apple silicon and Intel Macs.

## Install

1. On this page, click **Releases** (on the right), then download **Kindle-Drop-…-mac.zip** from the newest release.
2. Open the zip if your Mac didn't already, and drag **Kindle Drop** into your **Applications** folder.
3. Double-click Kindle Drop. Because it isn't from the App Store, macOS shows a warning the first time. Click **Done** (not Move to Trash).
4. Open **System Settings**, click **Privacy & Security**, scroll down, and click **Open Anyway** next to the line about Kindle Drop. Enter your Mac password if asked, then click **Open Anyway** again.

You only do steps 3 and 4 once. After that, Kindle Drop opens normally.

## Set up (first launch)

The Setup screen has three steps.

1. **Your Kindle's email address.** Click **Open Amazon's Send to Kindle page**, sign in to Amazon, copy the address for your Kindle (it ends in @kindle.com), and paste it in.
2. **Your Gmail.** Enter your Gmail address and a Gmail **app password**, not your regular password. Click **Make an app password** to create one; Google only offers app passwords when 2-Step Verification is on for your account. Paste the 16 letters Google shows you (spaces are fine).
3. **Let Amazon accept mail from your Gmail.** Click **Open Amazon's approved sender list**, go to **Preferences**, then **Personal Document Settings**, then **Approved Personal Document E-mail List**, and add your Gmail address. Amazon ignores mail from addresses that aren't on this list.

Click **Check Gmail Sign-In** to test it, then **Save**. The app password is kept in your Mac's keychain, so you stay signed in. The gear button at the bottom right brings Setup back any time.

## Send a book

Drag an EPUB onto the window (or click **Choose…**), then click **Send**. Books usually reach the Kindle within a few minutes.

## Good to know

- **Size limit:** Gmail sends files up to 25 MB, so that's the largest book Kindle Drop can send.
- **Sent folder:** Gmail keeps a copy of each email in your Sent folder, and those copies use some of your Google storage.
- **If a book doesn't arrive:** Amazon emails your Gmail when it can't take a book, for example when the file is damaged or the Gmail address isn't on the approved list.
- **New Google password:** Changing your Google password cancels app passwords. Make a new one and paste it into Setup.
- **After an update:** macOS may ask once whether Kindle Drop can use its saved password. Click **Always Allow**.
- **Removing it:** Drag Kindle Drop from Applications to the Trash. Its saved password appears in Keychain Access as "Kindle Drop (Gmail app password)" if you want to delete that too.

Kindle Drop isn't made by or connected with Amazon.

## Building it yourself

GitHub builds the app automatically (see `.github/workflows/build.yml`). To build on your own Mac instead, install Apple's Command Line Tools (`xcode-select --install`) and run `bash build.sh` in this folder.
