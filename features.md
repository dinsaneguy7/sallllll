# KioskKhata — Features & UI/UX Guide

A simple overview of everything currently built in KioskKhata (schema `v1.8`, offline-first Flutter mobile + Web app).

---

## 1. Offline-First & Security
- **100% Offline:** Works without internet, cloud APIs, or external fonts/CDNs. All data is saved locally on the device (`SharedPreferences` / Web `localStorage`).
- **Owner PIN Lock:** Owners register and sign in with a **4–6 digit PIN** (stored hashed with salted HMAC-SHA256, never plain text).
- **Co-Owners / Admins:** Add multiple owners/admins; optionally mark an owner as someone who also serves customers.
- **Staff Login:** Each staff member gets an auto-generated Staff ID (e.g. `S-01`, `S-02`) and password for self-service status updates.
- **PIN-Gated Setup & Sensitive Actions:**
  - When the store is **Live**, the **Owner Dashboard** opens directly without asking for a PIN.
  - Entering **Setup Hub**, unlocking staff toggles, **Hand Off**, and **Cancel Service** require Owner PIN verification.

---

## 2. Store & Service Setup
- **Business Details:** Store name, location, phone, opening/closing hours, and weekly off-days.
- **Unlimited Service Tree:** Organize services into nested categories and final bookable items (unlimited depth).
- **Shared Pricing (`same_price`):** Set one common price on a category so every item inside inherits it automatically.
- **Shared Visuals (`same_visuals`):** Attach images (upload or URL cached offline) on a category and share them with child items.
- **Duration Rules:** Choose **Fixed** duration (e.g. 20 min) or **Dynamic Range** (min–max min + optional passive buffer time, e.g. hair color processing).
- **Staff & Service Linking:** Add staff with optional custom shifts (including **overnight shifts**). Assign only the final (leaf) services each staff member can perform, with tri-state category checkboxes.
- **Readiness Check & Go Live:** Checks for missing store info, services, or staff links. Blocks **Go Live** until all errors are fixed and confirmed with an Owner PIN.
- **Delete Safety Guards:** Prevents deleting a service or deactivating a staff member who is currently referenced by a waiting or active customer.

---

## 3. Customer Kiosk (Walk-In Registration)
- **Name + Daily Token:** Customers check in with just their **name** and get a daily auto-numbered token (`T-001`, `T-002`, ...) that resets each day (no face scan or camera).
- **Multi-Service Booking:** Select one or more final services in a single visit.
- **Per-Service Staff Picker:** Choose **Anyone / Fastest** or a specific eligible present staff member for each service, with live preview showing busy status, minimum wait time, and projected queue number.
- **Edit Booking:** Waiting customers can edit their name, add/remove services, or change their preferred staff anytime before starting.

---

## 4. Owner Dashboard (Live Queue & Staff Grid)
- **Live Queue List Panel:** Top rounded card with auto-derived live count pills (`Active`, `Waiting`, `Hold`, `Unpaid`, `Done`, `Left`).
- **Quick Shortcuts:** Prominent **New Customer** (opens Kiosk) and **Staff Login** buttons right below the queue panel.
- **Live ETA & Status Badges:** Automatic greedy ETA estimates (`HH:MM–HH:MM`), queue position (`#1 in queue`), and color-coded badges (`Ready now`, `Serving`, `In buffer`, `Between services`, `Running late`, `No eligible staff`).
- **Per-Service Progress Tracking:**
  - Start each service individually with an eligible staff member.
  - **Same-Customer Multi-Service:** One hands-on staff member can start multiple services on the **same** seated customer right away (other staff stay blocked while that staff is hands-on, and that staff stays blocked from starting a different customer).
  - **Preferred-Staff Override Audit:** Starting a service with someone other than the customer's preferred staff prompts for a pre-added override reason (customizable by the owner via **Reasons**).
  - **Buffer Mode & Live Alerts:** Move services with buffer time into passive **Buffer** to free the staff immediately. Auto-refreshes every 15 seconds with a live countdown and a **Buffer ready** alert banner when time hits 0.
- **Mid-Visit Adjustments:**
  - **Undo Start** (reason required, logged).
  - **Hand Off** active service to another eligible free staff (Owner PIN required).
  - **Add Service** to a waiting or active customer.
  - **Cancel Service** on a waiting service (reason + Owner PIN required, logged).
  - **Hold / Resume** for no-show waiting customers.
  - **Left** button to mark a waiting or on-hold customer who walked out.
  - **Overnight Carry-Over:** Active/buffering tickets remain visible across midnight.
- **Staff Status Grid (2-Column):** Color-coded cards (`Free`, `Busy`, `Running late`, `Off shift / Off day`, `On Break`, `On Leave`). Direct toggles stay locked until the Owner unlocks with PIN (or staff logs in to update their own status).

---

## 5. Pay & Complete (Combined Billing — `v1.8`)
- **One Bill Per Customer:** Customers pay **once for all their services combined** — never per individual service.
- **Auto-Open Checkout:** Automatically opens the **Pay & Complete** dialog when the last remaining service is marked **Done**. Also available anytime via the **Pay & Complete** button on active customer cards.
- **Flexible Pricing Adjustments:**
  - **No Discount** (full subtotal)
  - **Fixed Off** (flat amount deducted)
  - **% Off** (`0–100%`, rounded)
  - **Custom Total** (enter any exact final amount — supports both discounts and higher custom pricing)
- **Payment Methods & Notes:** Choose **Cash**, **QR / Online**, **Card**, or **Other**, plus an optional note (e.g. discount reason or reference).
- **Live Summary Box:** Shows each service with staff and unit price, **Subtotal**, **Discount / Custom Adjustment**, and bold **Total to Pay**.
- **Pay Later / Ready to Pay:** Dismissing checkout keeps the customer in a **Ready to Pay (Combined Services)** section with a **Pay Now** button so no bill is lost.
- **Paid Today Footer:** Compact summary at the bottom of the Queue List showing today's paid customer count and total collected.
- **Audit Log & Guards:** Records payment summary in the customer's action log, blocks double payment, and blocks payment for customers who left.

---

## 6. UI/UX Polish & Stability
- **Modern Material 3 (`material_ui`):** Clean offline theme with rounded cards, clear color coding, and zero analyzer warnings (`No issues found!`).
- **Crash-Safe Dialogs:** Proper `StatefulWidget` dialogs prevent premature controller disposal on Flutter Web animations.
- **Overflow-Safe Dropdowns:** Expanded dropdowns with ellipsis text prevent horizontal overflow on narrow mobile screens.

---

## 7. Not Included Yet (Deferred)
- Staff payments / payroll & commissions
- Formal printable/PDF receipts
- Revenue reports, analytics & charts
- Cloud sync / multi-device backup
- Customer face scan / camera
