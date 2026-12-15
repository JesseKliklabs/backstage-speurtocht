# Backstage speurtocht · 180 Days of CrossWise

Webapp voor de backstage speurtocht op donderdag 21 januari 2027 in De Oosterpoort. Gemaakt door projectgroep 3 van de minor Eventmanagement (Hanze) voor CrossWise / SPOT.

| Pagina | Voor wie |
|---|---|
| [`/`](https://jessekliklabs.github.io/backstage-speurtocht/) | Bezoekers: de live app op hun telefoon |
| [`/crew.html`](https://jessekliklabs.github.io/backstage-speurtocht/crew.html) | Crew: voortgang en scores van alle groepjes (inloggen) |
| [`/qr.html`](https://jessekliklabs.github.io/backstage-speurtocht/qr.html) | Crew: QR-codes per locatie en per groepje om te printen |
| [`/demo/`](https://jessekliklabs.github.io/backstage-speurtocht/demo/) | Pitchversie met voorbeeldvragen en demo-bediening |

## Hoe de tijd telt

De tijd per vraag loopt van het scannen van de QR-code bij een locatie tot het vastzetten van het antwoord, met een maximum per vraag (`limitSeconds` in `config.js`). Aan het eind worden die tijden opgeteld. Lopen tussen de locaties telt niet mee. De database meet de tijd zelf en de telefoon ook; de hoogste telt.

Uitslag: hoogste score wint, bij gelijke score de kortste tijd bij de vragen.

## De goede antwoorden staan niet in deze code

Deze repository is openbaar. De vragen en antwoordmogelijkheden staan in `data.js`, maar welk antwoord goed is, staat alleen in de database (tabel `answer_key`). De uitslag in de app toont alleen de score en de tijd, niet welke antwoorden goed waren. Zo kunnen groepjes die klaar zijn niets doorvertellen en levert een nepgroepje geen antwoorden op. De crew maakt de goede antwoorden bekend bij de afsluiting. Zet de goede antwoorden dus nooit in deze repository.

## Database koppelen (Supabase, eenmalig)

1. Maak een gratis account en een nieuw project op supabase.com.
2. Ga naar **SQL Editor**, plak de inhoud van `supabase/schema.sql` en klik op **Run**.
3. Ga naar **Table Editor**, tabel `answer_key`, en vul per locatie de kolom `correct` in: 0 = A, 1 = B, 2 = C.
4. Crew toevoegen: maak onder **Authentication, Users** een gebruiker aan (e-mail en wachtwoord) en zet hetzelfde e-mailadres in de tabel `crew`.
5. Zet onder **Authentication, Sign In / Providers** de optie om nieuwe gebruikers zich zelf te laten aanmelden uit.
6. Vul in `config.js` de **Project URL** en de **publishable key** (of anon public key) in. Die key mag openbaar zijn. De secret key of service_role key hoort hier nooit.

Zonder gegevens in `config.js` draait de app in testmodus: alles werkt, maar er wordt niets opgeslagen en er is geen score.

## QR-codes scannen

Groepjes scannen de locatiecodes met de knop **QR-code scannen** in de app zelf. Zo blijven ze in dezelfde browser en raken ze hun voortgang niet kwijt. De eerste keer vraagt de telefoon toestemming voor de camera. Lukt dat niet, dan werkt de camera-app van de telefoon ook. De QR-lezer `vendor/jsQR.js` (jsQR 1.4.0, Apache-2.0) staat in deze repository, zodat de app niet van een andere website afhangt.

## Handig

- `#groep-07` achter de link: start met groepscode 07 (staat op de startcodes).
- `#plek-keuken` (of `foyer`, `tuinfoyer`, `sensor`, `kleedkamer`, `gang`): opent die locatie.
- `#en` of `#nl`: kiest de taal.
- `#reset`: wist de voortgang op deze telefoon, voor testen.
- Testgroepjes verwijderen: in Supabase, tabel `teams`, de rijen weghalen. Antwoorden gaan automatisch mee.
