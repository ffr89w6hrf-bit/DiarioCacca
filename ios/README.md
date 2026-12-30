# Diario Bimbi – iOS 1.0

Progetto nativo SwiftUI (iOS 17+), senza SDK esterni. Pronto per la compilazione di preflight su macOS con Xcode. Il bundle ID proposto è `com.gmigazzi.diariobimbi`: selezionare il team Apple Developer e confermare la disponibilità prima di archiviare e distribuire.

## Funzioni

- Calendario mensile, riepilogo evacuazioni, registrazione con un tocco delle icone.
- Profili indipendenti, icone preferite e dettagli facoltativi. Bristol disattivata all'inizio; nessun valore predefinito.
- Eventi aggiuntivi: tentativo fallito, perdite, mal di pancia, aria, farmaci, acqua, alimentazione, febbre, vomito, pipì, sonno, nota.
- Statistiche descrittive per periodo e report PDF con note opzionali.
- Notifica giornaliera opzionale, generica; nessuna valutazione clinica.
- JSON locale, scrittura atomica, protezione del file con iOS Data Protection, esclusione dei dati dal backup automatico, schermata offuscata quando l'app è inattiva. Nessun account o traffico di rete.
- Backup manuale JSON e importazione non distruttiva, con anteprima, deduplicazione e conflitti non sovrascritti.

## Migrazione dal DiarioCacca web originale (da completare solo dopo la verifica della build iOS)

1. Non disinstallare la PWA e non cancellare i dati di Safari.
2. Una volta pubblicata su **lo stesso identico indirizzo** la modifica web inclusa in questo ramo, aprire la PWA originale sul dispositivo che contiene lo storico. Se non appare il pulsante di esportazione, chiuderla e riaprirla dopo il collegamento a Internet.
3. Toccare “Esporta storico per Diario Bimbi” e salvare il file JSON in File, in un luogo privato.
4. Nell'app nativa creare il profilo corretto e selezionarlo. In Impostazioni > Importa diario / backup scegliere il file. Verificare l'anteprima e confermare. Ogni data conserva il conteggio e la nota originali; nessun orario o tipo Bristol viene inventato.
5. Confrontare i totali mese per mese. Conservare il file di backup e la vecchia app fino a quando tutto è stato verificato.
6. Gli eventi web aggregati non vanno confusi con eventi individuali. L'importazione dello stesso file sullo stesso profilo non duplica i dati; una diversa versione dello stesso giorno risulta in conflitto, senza sostituire la registrazione già importata.
7. I backup nativi si uniscono per ID dei profili e degli eventi: per ora è trasferimento manuale, non sincronizzazione live. Se le due persone creano autonomamente profili identici, i loro ID sono diversi. Per condivisione familiare futura servirà una soluzione di condivisione privata verificata.

## Build
- `swift test --package-path ios` verifica il modello.
- Aprire `ios/DiarioBimbi.xcodeproj` in Xcode, selezionare il target DiarioBimbi e il team Apple Developer.
- Il workflow iOS Preflight verifica test e compilazione unsigned per il simulatore.
- Per TestFlight: registrare il bundle ID su Apple Developer, creare la scheda app in App Store Connect, configurare il signing e il profilo di distribuzione, archiviare e caricare dal sistema di build macOS autorizzato. Il ramo non carica automaticamente una build e non contiene segreti.

## Limiti
Non è ancora prevista sincronizzazione iCloud, condivisione live, widget o Face ID. Non importare dati reali finché il percorso di migrazione non è stato provato su iPhone con dati fittizi. Nessun dato di bambini, backup o screenshot reali deve essere committato in GitHub.
