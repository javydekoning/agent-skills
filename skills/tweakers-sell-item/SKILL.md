---
name: tweakers-sell-item
description: Sell an item on Tweakers Vraag & Aanbod through browser control. Finds the product in the Pricewatch, proposes 70% of the new price, fills in the Dutch ad form and places the ad after the user confirms. Use when the user wants to sell something, sends a photo of an item to sell, or mentions Tweakers V&A, "vraag en aanbod" or "te koop zetten".
metadata:
  author: Javy de Koning
  version: "1.0"
---

# Sell an item on Tweakers Vraag & Aanbod

Turn "sell my X", or a photo of X, into an ad. The ad is in Dutch; talk to the user in their own language. **Nothing is placed until the user says yes.**

## Requirements

A browser you can control that keeps the user's Tweakers login. In Orca, use the built-in browser (load the `orca-cli` skill): `eval --expression`, and `fill`, `check`, `select` and `upload` with `--selector`. Don't use fetch tools or `curl`.

## What the user does themselves

Bring the page into view (in Orca: `tab switch --focus`), ask, then wait until they say it's done:

- **Login**, on a sign-in page or "Voor deze functionaliteit moet je ingelogd zijn". Never ask for or type their password.
- **Robot check**, "Bevestig dat je geen robot bent". Don't click it for them.

On the cookie wall, decline: "Instellen", then "Alles weigeren".

## Procedure

### 1. Identify the item

Get the name and the exact variant: platform, edition, size or model number. From a photo, read the box or label.

### 2. Find the product

Open `https://tweakers.net/pricewatch/zoeken/?keyword=<URL-encoded name>`, then run this in the page to list each result's product id, name and price:

```js
JSON.stringify(Object.values([...document.querySelectorAll('a[href*="/pricewatch/"]')].reduce((found, a) => {
  const id = a.href.match(/\/pricewatch\/(\d+)\//)?.[1];
  const text = a.textContent.trim();
  if (!id || !text || a.href.includes('#')) return found;
  found[id] ??= { id };
  if (text.includes('€')) found[id].price ??= text;
  else if (!/\d+ prij(s|zen)$/.test(text)) found[id].name ??= text;
  return found;
}, {})))
```

- Take the exact variant, not the first result. "Zelda Breath of the Wild" is `553855` on Switch, `2195048` on Switch 2 and `553759` on Wii U, plus special editions. If more than one fits, ask.
- No price means Pricewatch has no new price: ask the user for the asking price.
- No match: try a shorter search or the model number. Still none: use the form without a product (step 4) and ask for the asking price.

### 3. Work out the price

A price from the user wins. Otherwise take 70% of the new price and round up to whole euros: € 54,63 × 0.7 = 38.24, so **€ 39**. An exact result stays (€ 70 gives € 49). Prices are in Dutch notation: `€ 1.299,-` is 1299.

### 4. Fill in the form

Open `https://tweakers.net/aanbod/nieuw/aanbod/<id>/`. Without a product, open `https://tweakers.net/aanbod/nieuw/aanbod/`, pick a category under "Zoek categorie" and write a title.

| Field             | Selector                                                    | Value                         |
|-------------------|-------------------------------------------------------------|-------------------------------|
| Omschrijving      | `#row_advertisement_form_description [contenteditable]`     | See below                     |
| Prijs             | `#advertisement_form_price_price`                           | Whole number, without €       |
| Leeftijd onbekend | `#advertisement_form_productAgeUnknown`                     | Check for games, see below    |
| Leeftijd, months  | `#advertisement_form_productAge`                            | Age of the product, see below |
| Staat             | `#advertisement_form_productState`                          | `goede staat`, see below      |
| Verzendkosten     | `#advertisement_form_deliveryCosts`                         | `1` (Inclusief)               |
| Photos            | `#row_advertisement_form_images input[type=file]:not([id])` | The user's photos of the item |

- **Leeftijd** is how old the product is. For a game, check "Onbekend". For anything else, ask the user before filling in the form, unless they already said; check "Onbekend" if they don't know.
- **Omschrijving:** use the user's wording if given, translated to Dutch if needed. Otherwise, for a game: `Spel uitgespeeld, mag naar de volgende`. For anything else, one short Dutch sentence in that tone, such as `Niet meer in gebruik, mag naar de volgende`. State only what the user said or the photo shows: don't guess "compleet" or "garantie".
- **Staat** values: `nieuw` (Nieuw), `goede staat` (Goed), `gebruikssporen` (Zichtbaar gebruikt), `defect` (Met gebreken).
- **Description editor:** the hidden `textarea` stays empty while you edit, so read the editor's text to check it.
- **Photos** are public. If you see a photo but have no file for it, ask the user for the file or to add it in the browser.
- Leave the other prefilled fields (title, Particulier, Vraagprijs, location, delivery and payment methods) unless the user asks. If another required (`*`) field is empty, ask.

### 5. Confirm

Always, also when the user named the price. Read the values back from the page and show:

- title, and the product with its Pricewatch link (without a product: the category)
- new price and asking price
- description, condition, age and number of photos
- shipping costs, delivery methods and payment methods

Ask whether to place it. Only a yes to this summary counts, not a "just place it" from earlier. After any change, show it again and ask again.

### 6. Place the ad

Only after a yes, click `#advertisement_form_submit_submit` ("Advertentie opslaan"), then look at what follows:

- **The ad:** check its price and description, and give the user the link.
- **Form errors:** fix them. If that changes a value, confirm again.
- **Anything else,** such as an extra step or a paid option: show the user and let them choose.

Don't click submit a second time before checking that the ad doesn't already exist.

## Several items

Handle them one at a time, each with its own confirmation.
