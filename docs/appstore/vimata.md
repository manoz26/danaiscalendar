# Υποβολή στο App Store

**Η 1.0 (build 12) υποβλήθηκε στις 13/12/2026.** Ό,τι έχει μπει στο App Store Connect:

- Δωρεάν, σε 174 χώρες (όλες εκτός από την ηπειρωτική Κίνα, που ζητάει δικές της άδειες). Όχι στο Mac App Store, γιατί δεν έχει δοκιμαστεί σε Mac.
- Ηλικία 4+, «Data Not Collected», χωρίς περιεχόμενο τρίτων, αυτόματη κυκλοφορία μόλις εγκριθεί.
- Απόρρητο: https://manoz26.github.io/danaiscalendar/privacy.html και `privacy-el.html`. Βοήθεια: https://manoz26.github.io/danaiscalendar/ και `el.html` (branch `gh-pages`).
- Εικόνες: iPad 13" και iPhone 6.3" (1206×2622). Για iPhone η Apple ζητάει πια το μεσαίο μέγεθος· το 6.9" είναι προαιρετικό.

**Η 1.0 (12) εγκρίθηκε και είναι στο App Store:** https://apps.apple.com/gr/app/danais-calendar/id6832780000

**Για την επόμενη έκδοση:** νέο `MARKETING_VERSION` στο `project.yml`, push στο `main`, και μετά στο App Store Connect το + δίπλα στο «iOS App», «What's New» στις δύο γλώσσες, νέο build, υποβολή.

Παρακάτω μένουν τα βήματα όπως γράφτηκαν για την πρώτη υποβολή.

Όλα γίνονται στο https://appstoreconnect.apple.com → Apps → Danai's Calendar. Κάνε τα με τη σειρά.

## 1. Μία φορά, στον λογαριασμό
- **Business → Agreements:** αν ζητάει να αποδεχτείς όρους, τους διαβάζεις και τους αποδέχεσαι εσύ.
- **Business → Compliance (Digital Services Act):** δηλώνεις αν είσαι «trader» (έμπορος). Χωρίς αυτή τη δήλωση η εφαρμογή δεν βγαίνει στην Ευρωπαϊκή Ένωση. Αν δηλώσεις ότι είσαι, η Apple δείχνει δημόσια διεύθυνση, τηλέφωνο και email. Η απάντηση εξαρτάται από εσένα (αν την κυκλοφορείς ως επαγγελματική δραστηριότητα)· αν έχεις αμφιβολία, ρώτα τον λογιστή σου.

## 2. App Information
| Πεδίο | Τι βάζεις |
|---|---|
| Name, Subtitle | από τα `listing-en.md` και `listing-el.md` (προσθέτεις και τη γλώσσα Greek) |
| Category | Productivity, δεύτερη Lifestyle |
| Content Rights | Δεν περιέχει περιεχόμενο τρίτων |
| Age Rating | «No» / «None» σε όλες τις ερωτήσεις (δεν έχει ίντερνετ, συνομιλίες, αγορές ή διαφημίσεις) |

## 3. Pricing and Availability
Δωρεάν (0), σε όποιες χώρες θέλεις.

## 4. App Privacy
- **Privacy Policy URL:** η σελίδα απορρήτου (αγγλικά και ελληνικά).
- «Do you or your third-party partners collect data from this app?» → **No**. Θα γράψει «Data Not Collected».
- Πατάς **Publish**.

## 5. Η σελίδα της έκδοσης 1.0
- **Screenshots:** iPad 13" και iPhone 6.9", ανά γλώσσα, με τη σειρά των αριθμών τους.
- **Promotional Text, Description, Keywords:** από τα `listing-*.md`.
- **Support URL:** η σελίδα βοήθειας. Η Apple θέλει εκεί πραγματικό τρόπο επικοινωνίας.
- **Copyright:** `2026` και το όνομα του λογαριασμού.
- **Build:** διαλέγεις το build της 1.0 από το TestFlight.
- **App Review Information:** το όνομα, το τηλέφωνο και το email σου (τα βλέπει μόνο η Apple). «Sign-in required» κλειστό. Στο Notes ό,τι λέει το `review-notes.md`.
- **Version Release:** «Manually release», για να βγει όταν πεις εσύ.

## 6. Υποβολή
**Add for Review** → **Submit to App Review**. Αν γράψουν κάτι ή απορρίψουν, φέρε μου το μήνυμά τους όπως είναι.
