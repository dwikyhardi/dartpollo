---
layout: ../layouts/DocsLayout.astro
title: Start without Dart
description: Download the mock server as one file and open it, without installing Dart.
---

<header class="page-lead">

# Start without Dart

Download the [mock server](../mock-server/) as one file, open it, and use the control page in your browser. You do not need Dart.

</header>

> **For your own computer only.** The mock server is a tool for local development. By default, other computers cannot reach it, and you must never put it on the internet.

## Download

1. Open the [releases](https://github.com/dwikyhardi/dartpollo/releases). Choose the newest one with a name that starts with `dartpollo_mock-v`, such as `dartpollo_mock-v0.2.0`.
2. Download the zip file for your computer:

   | Computer | File |
   |---|---|
   | Mac with Apple silicon (M1 or newer) | `dartpollo_mock-macos-arm64.zip` |
   | Mac with an Intel processor | `dartpollo_mock-macos-x64.zip` |
   | Windows | `dartpollo_mock-windows-x64.zip` |
   | Linux | `dartpollo_mock-linux-x64.zip` |
   | Linux on ARM | `dartpollo_mock-linux-arm64.zip` |

3. Unzip it. It holds one file: `dartpollo_mock`, or `dartpollo_mock.exe` on Windows.
4. Move the file into the folder with your schema, such as `schema.graphql`. If you do not have the schema as a file, the file can be anywhere. The control page then asks for the schema.

To see which Mac you have, open the Apple menu and choose **About This Mac**. **Chip** means Apple silicon, and **Processor** means Intel.

## Open it

Double-click the file. A window opens with the messages of the server, and the control page opens in your browser. On Linux, start it in a terminal with `./dartpollo_mock`.

The first time, your computer may warn you, because the file is not signed. The next sections show what to do.

Without a schema, the control page asks for one. Choose the schema file, or give the address of a GraphQL server to read the schema from. The server saves it next to itself and uses it from then on. If the settings of your project name a schema file that is not there, the control page says where to put that file instead.

The control page shows the GraphQL address for your app, such as `http://127.0.0.1:4000/graphql`. [Emulators and phones](../mock-server/#emulators-and-phones) lists the addresses for emulators and phones.

## The first time on a Mac

**macOS 14 and older** say that "dartpollo_mock" cannot be opened because the developer cannot be verified.

1. Click **Cancel**.
2. Right-click the file, or click it while you hold down Control, and choose **Open**.
3. Click **Open** in the message.

**macOS 15 and newer** say that Apple could not verify "dartpollo_mock".

1. Click **Done**.
2. Open **System Settings**, then **Privacy & Security**.
3. Scroll down to **Security**, and click **Open Anyway** next to the message about `dartpollo_mock`.
4. Open the file again, and click **Open Anyway**. Enter your password if your Mac asks for it.

Or use Terminal. Type `cd` and a space, drag the folder with the file into the Terminal window, and press Return. Then run:

```bash
xattr -d com.apple.quarantine dartpollo_mock
```

You only need to do this once.

## The first time on Windows

SmartScreen says "Windows protected your PC".

1. Click **More info**.
2. Click **Run anyway**.

## The first time on Linux

If the terminal says "Permission denied", make the file executable, then start it again:

```bash
chmod +x dartpollo_mock
./dartpollo_mock
```

## Stop it

Close the window of the server, or press Ctrl+C in it. Changes to the data are lost when it stops, unless the settings keep them in a file.

## Next steps

- Put a `dartpollo_mock.yaml` next to the server to choose data and failures. [Settings](../mock-server/#settings) shows how.
- To use the server from a phone on the same Wi-Fi, see [Phones on the same Wi-Fi](../mock-server/#phones-on-the-same-wi-fi).
