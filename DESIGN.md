---
name: Support Inbox
description: Native macOS interface for a WsprryPi inbox and separate manual inspection.
---

# Support Inbox

## Overview

Manual launch shows downloaded WsprryPi pairs. Keep the source and check state visible, and let the maintainer open the selected pair for inspection. Demo mode retains its own split view.

## Colors

Use native macOS selection highlighting and system label colors. The detail pane uses green checkmarks for passed checks, red crosses for mismatches, orange triangles for blocked steps, blue clocks for pending steps, and neutral marks for unavailable evidence. Unknown results never receive a checkmark. Pair each status and result with a symbol and readable text so the meaning survives a change of appearance.

## Typography

Set the selected project and case in bold SwiftUI title2. Use headline for the folder and selected status, body for explanations and checks, and subheadline for the status bar. Use monospaced digits for received times and the last check.

## Layout

Live and demo use one inbox with a minimum size of 820 × 570 points. A resizable sidebar (185–240 points, ideally 205) places Inbox and Archived above Projects and Status. The main pane keeps check, search, and settings above the table. The footer shows live monitoring and temporary feedback or sample counts and the simulation notice.

A draggable divider separates the sortable table (minimum height 140 points) from the scrolling record (minimum height 230 points). Give the record 20 points of padding. Align check names and results in two columns with 32 points between columns and 8 between rows.

## Elevation & Depth

Native split panes and dividers separate the work areas. The inbox adds no custom shadows.

## Components

**Submission queue** — Show Project, Case, Received, and Status, newest first by default. Distinguish an empty search from a table awaiting selection.

**Inspection summary** — Show only checks recorded for the selected pair. Keep inspection and file actions available in live mode. The contact card button switches the live table to sortable submission, name, email, and reference columns.

**Demo inspection record** — Follow the status with a wrapping explanation. Give receipt, ciphertext SHA-256, Dropbox content hash, decryption, and archive inspection separate rows. Expose each name and result together to assistive technology.

**Inspection** — Open a separate window with Import in the header. Keep project, origin, and collection quality above the inventory. Keep the untrusted-content warning visible above every preview. Use accessible text with an orange warning icon. A green check applies only to the named checks. Show delivery independently of collection quality and review status. Show plain text only on selection. Quarantine replaces the inventory with a reason and recovery action. Clear private content on close.

**Settings** — Live Accounts uses the shared reader and PIN controls. General handles login items. Demo exposes only sample storage and simulation.

## Do's and Don'ts

- **Do** keep demo labels “Sample data” and “Simulation only” visible even when a search returns no matches.
- **Don’t** present a successful transfer check as proof of archive inspection or a simulated result as authorization to accept a submission.
