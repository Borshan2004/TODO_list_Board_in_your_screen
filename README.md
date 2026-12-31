# TODO List Board on Your Screen (`MyGlassDashboard`)

A clean, tactile **paper moodboard & to-do list that lives right on your Windows desktop** — complete with a built-in **Moodboard Editor** desktop app so you never have to touch code or config files.

- 6 auto-sizing paper cards: **Schedule/Notes**, **To-Do List** (clickable checkboxes!), **Projects**, **Motivation Quote**, **WIP (Currently Learning)**, and a **Polaroid Photo Card**.
- Cards **grow and shrink automatically** as you add or remove lines — zero overlap.
- Comes with a **one-click automatic setup** that installs Rainmeter (if you don't have it), copies the board, registers the Moodboard Editor app in your Start Menu, applies the best settings, and places the board centered on your screen.
- **100% open source** using pure Windows PowerShell & built-in `.NET WPF` — no shady `.exe` files to download.

---

## Requirements

- **Windows 10 (64-bit)** or **Windows 11**
- **Nothing else!** You do **not** need to install Rainmeter, Git, Python, or Node.js beforehand — the installer handles everything automatically.

*(Note: This does not run on macOS or Linux because it uses Windows Rainmeter and PowerShell.)*

---

## How to Install (Choose Either Option)

### Option 1: One-Line Automatic Install *(Fastest — ~15 seconds)*

You don't need to download any ZIP file for this method.

1. Press **`Win + X`** on your keyboard and click **Terminal** (or press the **Windows key**, type **`PowerShell`**, and press **Enter**).
2. **Copy** the line below:
   ```powershell
   irm https://raw.githubusercontent.com/Borshan2004/TODO_list_Board_in_your_screen/main/Setup.ps1 | iex
   ```
3. **Paste** it into the window (right-click or press `Ctrl + V`) and press **Enter**.
4. Wait until you see **`Setup Complete!`** — your board will appear right on your desktop!

> If Windows asks for permission to install Rainmeter, just click **Yes**.

---

### Option 2: Download ZIP & Double-Click *(No commands needed!)*

Prefer clicking instead of typing commands? Follow these steps:

1. Scroll to the top of this GitHub page and click the green **`<> Code`** button.
2. Click **`Download ZIP`**.
3. Open your **Downloads** folder, **right-click** the downloaded `.zip` file, and click **`Extract All...`** → **`Extract`**.
4. Open the extracted folder (`TODO_list_Board_in_your_screen-main`).
5. **Double-click `Install.bat`**.

#### What if Windows shows *"Windows protected your PC"*?
That is normal for any `.bat` script downloaded from the internet that isn't digitally signed with a paid certificate.
1. Click **`More info`**.
2. Click **`Run anyway`**.

All code in this repository is plain-text and open source — you can open `Install.bat` and `Setup.ps1` in Notepad to inspect every single line yourself before running.

---

## Beginner's Guide: How to Use Your Board

### 1. Check Off To-Do Tasks
- Simply **single-click** any task on your desktop board to toggle its checkbox (`☐` ↔ `☑`). Your progress saves automatically!

### 2. Edit Your Tasks, Schedule, Projects, Quote, WIP, or Polaroid
You have **3 easy ways** to open the built-in **Moodboard Editor** app:
- **Way A:** Press the **Windows key**, type **`Moodboard Editor`**, and press **Enter**.
- **Way B:** **Double-click** any card heading on your desktop (e.g., `TO DO`, `PROJECTS`, `Daily Schedule`, etc.).
- **Way C:** **Right-click** anywhere on the board → click **`Open Moodboard Editor`**.

Inside the editor: add items, delete items, reorder items with `↑` / `↓`, check/uncheck tasks, and click **Save & Apply** to see your desktop update instantly!

### 3. Move the Board Anywhere on Your Screen
- **Click and drag** any card to reposition the whole board.
- Want to **lock it in place** so you don't accidentally drag it?
  Right-click the board → **`Settings`** → uncheck **`Draggable`**.

### 4. Reset All Completed Checkboxes
- Right-click the board → **`Reset Completed Tasks`**.

### 5. Update Later Without Losing Your Notes
Your personal notes and checked tasks are stored safely in:
```text
@Resources\UserData.inc
```
This file is **never overwritten** when you re-run the installer to get a new update from GitHub.

---

## Troubleshooting (Common Questions)

| Problem | Easy Fix |
| --- | --- |
| **The board disappeared or didn't show up** | Press `Win`, type **`Rainmeter`**, and open it. Or open **`Moodboard Editor`** from the Start Menu — it automatically starts Rainmeter and shows your board! |
| **The board looks cut off on a small laptop screen** | Click and drag it back toward the center. Or right-click the board → **`Settings`** → make sure **`Keep on screen`** is checked. |
| **Windows says "running scripts is disabled on this system"** | Use **Option 2 (`Install.bat`)**, which runs with `-ExecutionPolicy Bypass` automatically for that single run without changing your PC's security settings. |
| **Does it start automatically when I turn on my PC?** | Yes! Rainmeter automatically adds itself to Windows startup and restores your active board whenever you log in. |
| **I want to edit the raw text file manually** | Right-click the board → **`Edit Raw Notes File`**, save, then right-click → **`Refresh Moodboard`**. |
| **I ran from a `.rmskin` or copied manually and don't see Moodboard Editor in Start Menu** | Right-click the board → **`Install Editor to Start Menu`**. |

---

## How to Uninstall

You can remove it cleanly anytime:

1. **Quick way:** Open the repo folder (or your Rainmeter Skins folder → `MyGlassDashboard`) and double-click **`Uninstall.bat`**.
   - It deactivates the desktop board, removes the **Moodboard Editor** Start Menu shortcut & Windows Installed Apps entry, and **asks** before deleting your notes folder.
2. **Via Windows Settings:** Go to **Settings → Apps → Installed apps → Moodboard Editor → Uninstall** (this removes the editor shortcut and keeps your Rainmeter skin and notes safe).

*(Rainmeter itself is left installed so any other skins you use aren't affected.)*

---

## Project Structure

```text
TODO_list_Board_in_your_screen/
├── Install.bat                      # Double-click installer (Windows)
├── Setup.ps1                        # Full auto-setup (Rainmeter + skin + settings + editor)
├── Uninstall.bat                    # Clean uninstaller (optional keep-notes prompt)
├── MyGlassDashboard.ini             # Main Rainmeter skin layout & styles
├── README.md                        # This beginner-friendly guide
├── LICENSE                          # MIT License
└── @Resources/
    ├── Layout.lua                   # Dynamic 3-column auto-sizing layout engine
    ├── UserData.default.inc         # Starter demo notes (tracked in git)
    ├── UserData.inc                 # Your personal notes (auto-created, gitignored)
    ├── GenerateAssets.ps1           # Script used to generate the 9-slice paper textures
    ├── Images/                      # Paper card textures, washi tape & pushpin PNGs
    └── EditorApp/
        ├── LaunchEditor.ps1         # Built-in Moodboard Editor GUI (Windows WPF)
        ├── InstallApp.ps1           # Registers Start Menu + Installed Apps entry
        ├── UninstallApp.ps1         # Removes Start Menu + Installed Apps entry
        └── app.ico                  # Editor app icon
```

---

## License

Released under the [MIT License](LICENSE). Free to use, customize, and share!

Made by [Borshan2004](https://github.com/Borshan2004).
