# KioskBrowser 1.7.4 stand-alone - Deploy manuale

Versione: 1.7.4 stand-alone, 17 dicembre 2026. Destinazione: PC Windows 10/11 x64. Configurazione di esempio neutra, da adattare ai siti e all'identità Windows dell'organizzazione utilizzatrice. Procedura manuale, senza script di installazione. Provare inizialmente su un solo PC.

## Prerequisiti e download ufficiali

| Componente | Necessità | Verifica e installazione manuale |
| --- | --- | --- |
| Windows 11 x64 oppure Windows 10 x64 aziendale supportato | Obbligatorio | Impostazioni > Sistema > Informazioni: annotare edizione, versione e tipo di sistema a 64 bit. Verificare anche la copertura di supporto aziendale dell'edizione. |
| Microsoft Edge WebView2 Runtime Evergreen x64 | Obbligatorio, esterno al pacchetto | Cercare Microsoft Edge WebView2 Runtime tra le app installate. Se assente, scaricare Evergreen Standalone Installer x64 dalla pagina ufficiale sotto e avviarlo manualmente con i privilegi concordati dall'IT. |
| .NET Desktop Runtime 10 / .NET Runtime 10 | Incluso nel portable | Non installare separatamente per questo pacchetto self-contained. Non è richiesto il .NET SDK. |
| Librerie applicative e loader WebView2 | Incluse nell'eseguibile portable | Non scaricare singole DLL o pacchetti NuGet. Conservare l'eseguibile e la cartella Resources forniti. |
| Microsoft Edge browser | Utile al confronto SSO | Non sostituisce WebView2 Runtime. Usare il browser aziendale già gestito per la prova preliminare del sito. |
| Tastiera Windows | Componente del sistema, solo se serve la tastiera a schermo | Non sono previsti download. La funzione tastiera del Browser è inizialmente disabilitata; vedere il riferimento JSON per abilitarla consapevolmente. |
| Account Windows autorizzato al sito | Obbligatorio per il collaudo SSO | Login sul PC con l'account effettivo di utilizzo, autorizzazioni al sito e policy di autenticazione gestite dall'IT. Nessuna credenziale nel config. |

Download WebView2: [pagina Microsoft ufficiale](https://developer.microsoft.com/en-us/microsoft-edge/webview2/), sezione Download the WebView2 Runtime > Evergreen Standalone Installer > x64. L'installer completo permette di trasferire il prerequisito anche se il PC non può scaricarlo direttamente. Il bootstrapper richiede invece il download durante l'installazione. L'installer non è incluso in questa consegna.

Per installazione per macchina usare il contesto amministrativo del collega IT; il Browser va poi eseguito come utente ordinario. Verificare l'editore Microsoft nelle proprietà dell'installer e nell'UAC. Seguire la procedura interattiva autorizzata, senza opzioni di installazione silenziosa. [Distribuzione e modalità di installazione Microsoft](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution).

Windows 10 Home/Pro ha terminato il supporto ordinario il 14 ottobre 2025. Non certificare genericamente ogni Windows 10: l'IT deve verificare edizione, manutenzione e compatibilità della versione specifica con .NET 10 e WebView2. Fonti: [ciclo di vita Windows 10](https://learn.microsoft.com/en-us/lifecycle/products/windows-10-home-and-pro), [sistemi supportati da .NET](https://learn.microsoft.com/en-us/dotnet/core/install/windows).

Non emerge dalla distribuzione la necessità di un redistributable Visual C++ separato su Windows 10/11. Non aggiungerlo preventivamente né cercare DLL su siti terzi: un eventuale errore di libreria va raccolto e analizzato con il nome esatto.

## Preparazione del PC

1. Identificare il PC di destinazione e annotare nome macchina, Windows/edizione/build, utente previsto e versione WebView2.
2. Verificare l'accesso HTTPS agli URL concordati e ai relativi redirect di autenticazione. Con rete dichiarata senza proxy, controllare che le impostazioni Windows non puntino a un proxy o PAC inatteso. Non modificarle automaticamente.
3. Confermare che l'utente disponga di un profilo locale utilizzabile e di spazio per cache, log e file temporanei. Non condividere il profilo WebView2 fra utenti o PC.
4. Verificare l'assenza di un'installazione preesistente nella destinazione. Se esiste, fermarsi e concordare conservazione e sostituzione; non sovrascriverla alla cieca.
5. Selezionare una cartella locale. Per la convenzione di progetto usare BaseRoot `C:\PPI\KioskBrowser`, con applicazione in `bin`. Creare le cartelle manualmente solo sul PC destinatario autorizzato.
6. Copiare il contenuto di `Browser` in `bin`, mantenendo `Resources\Icons` e `config.json` accanto all'eseguibile. Non eseguire il programma dentro lo ZIP o da una share di rete.

Il Browser scrive log e può gestire file laterali della configurazione nella cartella applicativa. L'IT deve concedere al solo utente previsto i permessi strettamente necessari nella cartella dedicata; non estendere Modify a gruppi generali o ad altre installazioni. Il programma non va avviato elevato. Questo layout non deve essere usato da un task o servizio privilegiato.

La cache WebView2 è normalmente in `%LOCALAPPDATA%\KioskBrowser\WebView2Data`; se il profilo non è scrivibile, il codice tenta un percorso sotto `%PROGRAMDATA%\KioskBrowser`. Un errore di accesso non si risolve eseguendo permanentemente il Browser come amministratore.

## Verifica della versione

Scaricare il pacchetto dalla release pubblica indicata dal distributore. Da Proprietà > Dettagli di KioskBrowser.exe controllare FileVersion `1.7.4.0`. Il pacchetto comprende Browser, risorse, configurazione di esempio e le due guide; non richiede script di installazione.

## Configurazione prima del primo avvio

1. Aprire `bin\config.json` con un editor di testo che salvi UTF-8. Non usare Word.
2. Sostituire `startUrl: "about:blank"` con l'URL HTTPS concordato. Il valore attuale è un segnaposto neutro: una pagina bianca è attesa finché non viene configurato un sito.
3. Per più pagine aggiungere pulsanti in `navigationOverlay.buttons`, usando l'esempio in [CONFIG_PARAMETRI.md](CONFIG_PARAMETRI.md). Il pulsante Home fornito apre la dashboard interna; il sito può essere aperto automaticamente da startUrl o da un pulsante URL dedicato.
4. Completare `allowedDomains` e `blockedDomains` se è richiesta una restrizione di navigazione. Le liste vuote del modello non limitano i siti: includere nella lista ammessa anche i redirect di autenticazione necessari, dopo averli identificati. Non usare URL completi come elementi di una lista di domini.
5. Lasciare `mqtt.enabled=false` e `autoUpdate.enabled=false`. La share sotto il dominio riservato `.invalid` è un segnaposto non operativo. Le due funzioni restano disabilitate in questa distribuzione stand-alone.
6. `proxySettings.useSystemProxy=true` non introduce un proxy dedicato: verificare l'ambiente di rete Windows. Vedere i limiti dei campi proxy nella guida parametri.
7. Salvare e chiudere l'editor. Conservare una copia della configurazione approvata prima del primo avvio e registrare la personalizzazione.

Per successive modifiche chiudere il Browser, salvare una copia di config e cambiarne soltanto i parametri necessari. Il programma supporta anche il reload del file, ma questa procedura manuale usa un riavvio controllato per verificare il risultato. Non cancellare o manipolare file `.meta`, journal o backup per aggirare un errore di integrità.

## Avvio e prova di funzionamento

1. Accedere come utente ordinario effettivo di utilizzo. Non avviare da una sessione amministrativa con un account diverso.
2. Fare doppio clic su `KioskBrowser.exe`. Creare, se utile, un collegamento desktop con destinazione all'eseguibile e cartella di avvio uguale a `bin`.
3. Se manca WebView2, terminare l'avvio e fare installare il prerequisito dall'IT. Se AppLocker/WDAC o antivirus bloccano l'app, registrare il messaggio e seguire il processo IT di autorizzazione; non disabilitare le protezioni.
4. Controllare apertura della pagina, navigazione, pulsanti e display. Da Informazioni annotare versione applicazione, runtime WebView2 e origine della configurazione. Una configurazione di fallback non equivale a config approvato caricato.
5. Verificare la chiusura con `Ctrl+Shift+Alt+X`. Il programma non è un confine di sicurezza sostitutivo delle policy Windows.

Non configurare avvio automatico, autologon, sostituzione della shell, task Scheduler o servizio. Un crash richiede l'intervento dell'operatore; non è previsto un watchdog in questo pacchetto.

## Collaudo Windows/SSO

Il codice abilita l'uso dell'account primario del sistema per SSO WebView2. Questo non garantisce accesso silenzioso per qualunque sito: contano identità, configurazione del PC, autorizzazioni, meccanismo del sito e policy MFA/Conditional Access. Il profilo WebView2 è distinto dal profilo del browser Edge.

| Passo | Verifica | Esito da registrare |
| --- | --- | --- |
| 1 | Nella stessa sessione Windows aprire il sito nel browser aziendale e svolgere una funzione autorizzata. | Utente riconosciuto, accesso consentito, eventuali richieste MFA documentate. |
| 2 | Aprire lo stesso sito in KioskBrowser dopo aver configurato startUrl. | Identità effettiva corretta e contenuto autorizzato. Non basta vedere la pagina di login. |
| 3 | Distinguere accesso con credenziali Windows/SSO da un login manuale seguito da cookie di sessione. | Modalità effettiva dichiarata; login manuale non va registrato come prova di SSO silenzioso. |
| 4 | Chiudere e riaprire KioskBrowser con la stessa config. `clearCacheOnStart=true` richiede di collaudare nuovamente l'accesso. | Nessun loop di autenticazione; richieste coerenti con la policy. |
| 5 | Verificare redirect e ritorno al sito quando vengono usate liste di domini. | Nessun blocco causato da un dominio legittimo mancante. |
| 6 | Provare eventuali input e tastiera a schermo soltanto se richiesti per l'uso reale. | Compilazione e invio corretti con l'utente effettivo. |

Se il sito non funziona neppure nel browser aziendale, verificare rete, DNS, certificati e autorizzazioni del sito. Se fallisce solo in KioskBrowser, raccogliere messaggio, ora, versione WebView2, config redatto e log pertinenti; verificare redirect, restrizioni di navigazione e policy per browser incorporati. Non introdurre password nel JSON, non disabilitare TLS e non copiare il profilo Edge nel profilo WebView2.

## Esito della prima prova e replica

Registrare per ciascun PC: versione Windows e WebView2, versione/hash del binario, revisione del config, pagina attesa, verifica identità/SSO, chiusura/riapertura ed eventuali limiti. Conservare i log solo attraverso il canale IT approvato: possono contenere URL o informazioni di sessione.

Estendere la distribuzione dopo l'esito concordato sul primo PC. Distribuire binario e configurazione approvati; non trasferire cache WebView2, cookie, profili utente, log o credenziali. Il collega IT esegue manualmente le stesse verifiche su ogni PC.

## Aggiornamento manuale e ritorno

Con AutoUpdate spento nessun aggiornamento applicativo viene prelevato automaticamente. Per una versione futura chiudere il Browser, conservare la cartella precedente e il config, verificare il nuovo pacchetto e sostituirlo solo con autorizzazione. Non sostituire l'eseguibile mentre è in uso. Per tornare alla consegna precedente chiudere il Browser e ripristinare il pacchetto e la configurazione precedentemente verificati.

Questa procedura non modifica la shell Windows e non crea task da disinstallare. L'eventuale rimozione manuale dell'applicazione riguarda la cartella dedicata e il collegamento desktop; cache e dati utente vanno trattati separatamente secondo le regole IT.
