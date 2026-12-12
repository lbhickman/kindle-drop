<p align="center"><img src="docs/icon.png" width="128" alt="Kindle Drop icon"></p>

<h1 align="center">Kindle Drop</h1>

<p align="center"><b>Send books to your Kindle with one drop.</b><br>
<a href="https://github.com/lbhickman/kindle-drop/releases/latest/download/Kindle-Drop-mac.zip">Download for Mac</a> · <a href="https://lbhickman.github.io/kindle-drop/">Website</a> · <a href="https://buymeacoffee.com/lbrianhickman">Buy me a coffee</a></p>

Kindle Drop is a small, free Mac app that sends EPUB and PDF books to a Kindle. You drop a book on its window, click **Send**, and it emails the book from your Gmail to your Kindle's Send to Kindle address. The app is under 1 MB and runs on macOS 12 or newer, on Apple silicon and Intel Macs.

## Install

1. Click **[Download for Mac](https://github.com/lbhickman/kindle-drop/releases/latest/download/Kindle-Drop-mac.zip)**.
2. Open the zip if your Mac didn't already, and drag **Kindle Drop** into your **Applications** folder.
3. Double-click Kindle Drop. Because it isn't from the App Store, macOS shows a warning the first time. Click **Done** (not Move to Trash).
4. Open **System Settings**, click **Privacy & Security**, scroll down, and click **Open Anyway** next to the line about Kindle Drop. Enter your Mac password if asked, then click **Open Anyway** again.

You only do steps 3 and 4 once. After that, Kindle Drop opens normally.

## Set up (first launch)

The Setup screen has two steps.

1. **Your Gmail.** Enter your Gmail address and a Gmail **app password**, not your regular password. Click **Make an app password** to create one; Google only offers app passwords when 2-Step Verification is on for your account. Paste the 16 letters Google shows you (spaces are fine).
2. **Your Kindle on Amazon.** Click **Open Amazon** and sign in to Amazon in the window that opens. Kindle Drop never sees your Amazon password. When your Kindle's address shows on the page, click **Use this address**. Then click **Copy** next to your Gmail address, and on Amazon's page click **Add a new approved e-mail address**, paste, and click **Add**. Amazon ignores mail from addresses that aren't on this approved list. When the window shows your Gmail as approved, click **Done**.

If you'd rather use your own web browser, click **Use my web browser instead**. On Amazon's Preferences page, open **Personal Document Settings**, copy your Kindle's address (it ends in @kindle.com) into Setup, and add your Gmail to the **Approved Personal Document E-mail List**.

Click **Check Gmail Sign-In** to test it, then **Save**. The app password is kept in your Mac's keychain, so you stay signed in. The gear button at the bottom right brings Setup back any time.

## Send a book

Drag an EPUB or PDF onto the window (or click **Choose…**), then click **Send**. Books usually reach the Kindle within a few minutes.

## Good to know

- **Size limit:** Gmail sends files up to 25 MB, so that's the largest book Kindle Drop can send.
- **Sent folder:** Gmail keeps a copy of each email in your Sent folder, and those copies use some of your Google storage.
- **If a book doesn't arrive:** Amazon emails your Gmail when it can't take a book, for example when the file is damaged or the Gmail address isn't on the approved list.
- **New Google password:** Changing your Google password cancels app passwords. Make a new one and paste it into Setup.
- **After an update:** macOS may ask once whether Kindle Drop can use its saved password. Click **Always Allow**.
- **Removing it:** Drag Kindle Drop from Applications to the Trash. Its saved password appears in Keychain Access as "Kindle Drop (Gmail app password)" if you want to delete that too.

## Support

Kindle Drop is free. If it saves you some time, you can [buy me a coffee](https://buymeacoffee.com/lbrianhickman).

Kindle Drop isn't made by or affiliated with Amazon. Kindle is a trademark of Amazon.com, Inc.

## Building it yourself

GitHub builds the app automatically (see `.github/workflows/build.yml`). To build on your own Mac instead, install Apple's Command Line Tools (`xcode-select --install`) and run `bash build.sh` in this folder.
