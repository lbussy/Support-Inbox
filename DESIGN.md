---
name: Support Inbox
description: Native macOS interface for a sample inbox and separate manual inspection.
---

# Support Inbox

## Overview

**The maintainer’s inspection record** keeps the queue and the evidence for one submission in view together. Manual launch opens Needs Review. Moving the selection updates the explanation and checks below the table.

## Colors

Use native macOS selection highlighting and system label colors. The detail pane uses green checkmarks for passed checks, red crosses for mismatches, orange triangles for blocked steps, blue clocks for pending steps, and neutral marks for unavailable evidence. Unknown results never receive a checkmark. Pair each status and result with a symbol and readable text so the meaning survives a change of appearance.

## Typography

Set the selected project and case in bold SwiftUI title2. Use headline for the folder and selected status, body for explanations and checks, and subheadline for the status bar. Use monospaced digits for received times and the last check.

## Layout

The inbox has a minimum size of 820 × 570 points. A resizable sidebar (175–240 points, ideally 205) groups filters under Projects and Status. The main pane keeps check, search, and settings controls above the content and the sample count and simulation notice below it.

A draggable divider separates the sortable table (minimum height 140 points) from the scrolling record (minimum height 285 points). Give the record 20 points of padding. Align check names and results in two columns with 32 points between columns and 8 between rows.

## Elevation & Depth

Native split panes and dividers separate the work areas. The inbox adds no custom shadows.

## Components

**Queue** — Show Project, Case, Received, and Status, newest first by default. Distinguish an empty search from a table awaiting selection.

**Inspection record** — Follow the status with a wrapping explanation. Give receipt, ciphertext SHA-256, Dropbox content hash, decryption, and archive inspection separate rows. Expose each name and result together to assistive technology.

**Inspection** — Open a separate window with Import in the header. Keep project, origin, and collection quality above the inventory. Use a green check for structural success and a simultaneous orange warning for unverified origin. Show plain text only on selection. Quarantine replaces the inventory with a reason and recovery action. Clear private content on close.

**Settings** — Use grouped forms for General and Projects. Keep login instructions next to the toggle and explain the session limit on monitoring. Accounts shows each project’s simulated Dropbox status, last check, and refresh control. Keep the local-only and verification notice visible. Security explains explicit local decryption. Storage shows the latest sample file and job totals with a note about database overhead.

## Do's and Don'ts

- **Do** keep “Sample data” and “Simulation only” visible even when a search returns no matches.
- **Don’t** present a successful transfer check as proof of archive inspection or a simulated result as authorization to accept a submission.
