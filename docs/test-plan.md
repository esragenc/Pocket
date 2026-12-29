# Pocket · Manual test plan

Go through this list from start to finish before every release (before uploading to TestFlight). The numbers use one sample scenario:
**salary 90,000 ₺, fixed expenses £1,200, debts in ₺, spending in £.** Example rate: £1 = 66.49 ₺
(if the live rate differs, recompute the expected numbers with the same formula).

Automated counterpart: `cd Packages/PocketCore && swift test` → `MixedCurrencyScenarioTests` and `CurrencyTests`.
Manual testing covers what automated tests cannot see: the keyboard, the screens and the save flow.

Amounts below are written in English number format; a Turkish-region device shows 90.000 and 66,49.

## 0. Setup

- [ ] Start clean with Profile › Reset (or delete the app in the simulator).
- [ ] Device language and region: one pass in **Turkish / Turkey** (comma decimal), one pass in **English / United Kingdom** (dot decimal). Both passes must give the same results.
- [ ] Internet on (rates will be fetched). Also do one pass in airplane mode (see section 6).

## 1. Amount field: type, delete, retype

In every amount field (onboarding salary, fixed expense, debt, expense keypad, record payment):

| Step | Keys | Expected (TR) | Expected (UK) |
|---|---|---|---|
| 1 | `9 0 0 0 0` | 90.000 | 90,000 |
| 2 | `⌫` | 9.000 | 9,000 |
| 3 | `⌫` | 900 | 900 |
| 4 | `0 0` | 90.000 | 90,000 |
| 5 | `⌫ 5` | 90.005 | 90,005 |
| 6 | Delete everything | empty, the field does not lock up | empty |
| 7 | `1 2 5 0 , 7 5` (TR) / `1 2 5 0 . 7 5` (UK) | 1.250,75 | 1,250.75 |
| 8 | `⌫ ⌫` | 1.250, | 1,250. |
| 9 | `⌫` | 1.250 | 1,250 |
| 10 | Try to type a third decimal digit | not entered | not entered |
| 11 | `8 0 , 5` on a Turkish keyboard in the UK region | — | 80.5 |

- [ ] No key is swallowed at any step: each digit key adds exactly one digit, each delete removes exactly one.
- [ ] The same holds when typing fast (4-5 keys per second).
- [ ] After saving, reopening the field for editing shows the same number; deleting a digit and typing it back leaves the record unchanged.

## 2. First launch (onboarding)

- [ ] Select **₺** in the currency segment; type 90000 in the salary field → "90,000 ₺".
- [ ] Select **£** in the fixed expenses segment; type 1200 → "£1 = 66.49 ₺ · 79,788 ₺" appears below (once the rate arrives).
- [ ] "Monthly spendable" = 90,000 − 79,788 = **10,212 ₺**.
- [ ] Swap the order: enter the expense in £ first, then change the salary currency → the expense currency **stays £** and does not turn into 1,280 ₺.
- [ ] Change the salary currency while the expense is empty → the expense currency follows the salary (the right default for someone using one currency).
- [ ] "Start" → Home: Left **8,680.20 ₺**, **no** rate warning.
  Left on Home = spendable − Savings envelope (15% by default): 10,212 × 0.85. That explains the difference from the 10,212 in onboarding; it is the savings share, not a bug.
- [ ] Profile › Fixed expenses: there is a "£1,200 · 79,788 ₺" row; opening it for editing shows currency £, amount 1,200.

## 3. Debts (₺)

- [ ] New debt: credit card, Garanti, 25000 ₺, plan 5000 ₺, due day 24. Selecting ₺ fills the interest field with 3.75; if the user changed it, switching currency does not overwrite it.
- [ ] New debt: loan, 60000 ₺, instalment 4000 ₺, 15 instalments, day 10.
- [ ] The Debts tab totals 85,000 ₺; on every card "Month start" equals the balance entered (even when added mid-month).
- [ ] The Debts tab totals 85,000 ₺. Home, Left: (10,212 − 9,000) × 0.85 = **1,030.20 ₺** (1,212 ₺ spendable, minus 15% savings).
- [ ] Payments › mark the card plan as paid → card 20,000 ₺; undo → 25,000 ₺ (the balance does not erode going back and forth).
- [ ] The Record payment screen opens with the planned amount (5,000); delete it all and retype, and the "Card balance" preview updates on every key. Typing 75000 shows a red warning that it is 50,000 ₺ more than the recorded debt.
- [ ] Debts › Garanti › Record payment 7500 → card 17,500 ₺; "Paid this month" 7,500; spendable 1,212 − 2,500 = **−1,288 ₺**, Left on Home is 85% of that and shows as negative (when the payment exceeds the plan, the payment is what gets deducted).
- [ ] Edit the debt: the amount field shows 17,500; delete a digit, type it back, save → unchanged.

## 4. Spending (£)

- [ ] Home + → the currency segment **is shown** above the keypad (because the rate is known). Select £.
- [ ] Type 4.50 → "= 299.21 ₺" below. Pick a category and save.
- [ ] Row in the list: "−299.21 ₺" with "£4.50" below. The receipt amount is preserved.
- [ ] + again → **£ is remembered**; switching to ₺ takes one tap.
- [ ] Save £62 → 4,122.38 ₺. Total spent 4,421.59 ₺; Left drops accordingly and goes negative rather than stopping at zero.
- [ ] Save it as a quick template and add from the template → same ₺ amount.
- [ ] 3 instalments → three equal parts, total identical to the last kuruş.

## 5. Changing the base currency

- [ ] Profile › Currency & rates › select £ › "Change" → the picker switches to "£ British Pound" immediately (the confirmation used to do nothing).
- [ ] Salary row "90,000 ₺ · £1,353.59" (the amount is unchanged and still labelled ₺).
- [ ] Fixed expense "£1,200" (now the base currency). Debts are labelled "₺" with the approximate £ value alongside.
- [ ] Rates screen: "£1 = 66.49 ₺" (derived from the known rate even when offline; never blank).
- [ ] Spendable: 1,353.59 − 1,200 − 135.36 = **£18.23** (rounding ±0.01); Left on Home is 85% of that.
- [ ] Switch back to ₺ → every number returns to its section 3 value.

## 6. No exchange rate (airplane mode)

- [ ] Reset, airplane mode, onboarding with salary ₺ + expenses £ → "Couldn't fetch the rate" warning, and spendable is **not shown** (blank instead of a wrong number).
- [ ] Start → a yellow card on Home saying the **£ rate is missing**. The Profile row shows the missing £ rate in red.
- [ ] The expense screen has **no** currency segment (you cannot enter a currency without a rate).
- [ ] On the rates screen type "£1 = 66 ₺" by hand and save → the warning disappears, spendable 90,000 − 79,200 = 10,800 ₺ (Left is 85% of that).
- [ ] Turn the internet on, "Update now" → the live rate arrives and overwrites the manual one (when automatic is on); Left updates.

## 7. Deleting

- [ ] Swipe an expense left on Home › Delete → it leaves the list; Spent and Left move back by its amount.
- [ ] Debts › tap a card › Delete › confirm → the card leaves the list; "Since month start" shows no phantom decrease.
- [ ] Edit a card with a zero balance (change the name or plan) → "Save" is enabled; for a loan or instalment debt the remaining balance cannot be 0.
- [ ] Delete a card that has a linked fixed expense (e.g. Netflix paid from Garanti) → the expense stays in Profile, becomes "Bank account", and still counts against the budget.
- [ ] Profile › edit a fixed expense › Delete → Left rises by the expense.
- [ ] Profile › delete an income → Left drops by the income; if negative, "Monthly shortfall" appears.
- [ ] Profile › Reset › Delete everything → first launch screen; close and reopen the app, still the first launch screen (no files left). The widget resets too.

## 8. Persistence

- [ ] Close and reopen the app: all amounts and currency labels are the same.
- [ ] Widget: same number and symbol as "Left today" on Home.
- [ ] Back up › Reset › Restore from backup → the numbers from sections 3-4 are the same.

## Known design decisions (not bugs)

- "Left" on Home is spendable minus the Savings envelope share (15% by default). Setting Savings to 0% in Profile › Envelopes makes the two equal.
- When the rate updates, the ₺ value of a £ fixed expense changes, and so does "Left"; expenses are locked to the rate of the day they were entered.
- Rounding is to the kuruş; a drift of at most 1 kuruş on a ₺→£→₺ round trip is normal.
