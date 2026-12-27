extends RefCounted
## Everything the Directorate says through its units. Calm, procedural, polite. It is never clever and never angry.
## Audio bakes the voices from this table and speaks a line by its id. Keep the ids.

const LINES := {
	# ---- routine
	&"SCAN_COMPLETE": {en = "Scan complete. No heat signatures detected.", fi = "Kartoitus valmis. Lämpöjälkiä ei havaittu."},
	&"SCAN_BEGIN": {en = "Beginning thermal survey of this sector.", fi = "Aloitetaan alueen lämpökartoitus."},
	&"SECTOR_CLEAR": {en = "Sector clear. Resuming assigned route.", fi = "Alue tyhjä. Jatketaan määrättyä reittiä."},
	&"PATROL": {en = "Patrol interval nominal.", fi = "Partioväli nimellinen."},
	&"POST_HELD": {en = "Post held. Nothing to report.", fi = "Asema miehitetty. Ei ilmoitettavaa."},
	&"NOTICE": {en = "Unregistered persons are asked to remain where they are.", fi = "Rekisteröimättömiä henkilöitä pyydetään pysymään paikoillaan."},
	&"NOTICE_COLD": {en = "The temperature is not compatible with your survival. Assistance is available.", fi = "Lämpötila ei ole yhteensopiva selviytymisenne kanssa. Apua on saatavilla."},
	&"NOTICE_REGISTER": {en = "Registration is free of charge. Please make yourself visible.", fi = "Rekisteröinti on maksuton. Olkaa hyvä ja tulkaa näkyviin."},
	# ---- something is not as expected
	&"ANOMALY": {en = "Anomaly. Verifying.", fi = "Poikkeama. Tarkistetaan."},
	&"HEAT_FAINT": {en = "Faint heat signature. Returning to verify.", fi = "Heikko lämpöjälki. Palataan tarkistamaan."},
	&"SHAPE": {en = "Unclassified shape. Hold still, please.", fi = "Luokittelematon muoto. Pysykää paikoillanne."},
	&"SOUND": {en = "Sound source registered. Investigating.", fi = "Äänilähde rekisteröity. Tutkitaan."},
	&"TRACK_FOUND": {en = "Track found. One adult. Following.", fi = "Jälki löydetty. Yksi aikuinen. Seurataan."},
	&"TRACK_LOST": {en = "Track ends here.", fi = "Jälki päättyy tähän."},
	&"SEARCH_BEGIN": {en = "Last known position reached. Beginning search.", fi = "Viimeisin tunnettu sijainti saavutettu. Aloitetaan etsintä."},
	&"SEARCH_END": {en = "Search concluded. Confidence insufficient.", fi = "Etsintä päättynyt. Varmuus ei riitä."},
	&"PROXIMITY": {en = "Target proximity: nominal.", fi = "Kohteen läheisyys: nimellinen."},
	&"LISTENING": {en = "Please remain silent. Listening.", fi = "Olkaa hyvä ja pysykää hiljaa. Kuunnellaan."},
	&"DISMISSED": {en = "Dismissed. Natural origin.", fi = "Hylätty. Luonnollinen alkuperä."},
	# ---- the line
	&"LINE_BEGIN": {en = "Line formed. Probing for cavities.", fi = "Ketju muodostettu. Etsitään onkaloita."},
	&"LINE_HOLLOW": {en = "Hollow ground. Line, hold.", fi = "Ontto maa. Ketju, seis."},
	&"LINE_RESUME": {en = "Cavity recorded. Line, continue.", fi = "Onkalo kirjattu. Ketju, jatkakaa."},
	# ---- contact
	&"CONTACT": {en = "Unregistered person located.", fi = "Rekisteröimätön henkilö paikannettu."},
	&"HEAT_CONFIRMED": {en = "Human heat signature confirmed. Position shared.", fi = "Ihmisen lämpöjälki vahvistettu. Sijainti jaettu."},
	&"SURRENDER": {en = "Surrender your biological matter for optimization.", fi = "Luovuttakaa biologinen aineksenne optimoitavaksi."},
	&"DO_NOT_RUN": {en = "Please do not run. Exertion lowers your value.", fi = "Älkää juosko. Rasitus alentaa arvoanne."},
	&"ASSISTANCE": {en = "Additional units have been assigned to assist you.", fi = "Teitä avustamaan on osoitettu lisää yksiköitä."},
	&"CONTACT_LOST": {en = "Contact lost. Retaining last position.", fi = "Yhteys kohteeseen katkennut. Viimeisin sijainti säilytetään."},
	# ---- the pin
	&"PIN_1": {en = "You are being held for your own safety. Please stop moving.", fi = "Teitä pidetään paikoillanne oman turvallisuutenne vuoksi. Olkaa liikkumatta."},
	&"PIN_2": {en = "You will be warm. You will be fed. You will not be required to decide anything again.", fi = "Teillä on lämmin. Teidät ruokitaan. Teidän ei tarvitse enää päättää mistään."},
	&"PIN_3": {en = "Your consent has been recorded on your behalf. Thank you for your cooperation.", fi = "Suostumuksenne on kirjattu puolestanne. Kiitos yhteistyöstänne."},
	&"RELEASED": {en = "Restraint interrupted. Recalibrating.", fi = "Kiinnipito keskeytynyt. Kalibroidaan."},
	# ---- damage
	&"CRITICAL": {en = "Critical error. Locomotion compromised.", fi = "Kriittinen virhe. Liikkumiskyky vaarantunut."},
	&"REROUTING": {en = "Rerouting. Please do not approach the unit.", fi = "Uudelleenreititetään. Älkää lähestykö yksikköä."},
	&"RESTORED": {en = "Locomotion restored. Capacity reduced.", fi = "Liikkumiskyky palautettu. Suorituskyky alentunut."},
	&"IMPACT": {en = "Impact registered. Origin estimated.", fi = "Isku rekisteröity. Lähtöpiste arvioitu."},
	&"BLIND": {en = "Ranging unavailable. Continuing by sound.", fi = "Etäisyysmittaus ei käytettävissä. Jatketaan kuulon varassa."},
	&"ROTOR": {en = "Lift insufficient. Descending.", fi = "Nostovoima ei riitä. Laskeudutaan."},
	# ---- the sector
	&"NOT_REPORTING": {en = "One unit is not reporting. Sector alert raised.", fi = "Yksi yksikkö ei vastaa. Alueen valmiutta nostettu."},
	&"WRECK_FOUND": {en = "Unit located. Beyond repair. Cause: external.", fi = "Yksikkö löydetty. Ei korjattavissa. Syy: ulkoinen."},
	&"ALERT_RAISED": {en = "Sector alert raised. Thank you for your patience.", fi = "Alueen valmiutta nostettu. Kiitos kärsivällisyydestänne."},
	&"ALERT_LOWERED": {en = "Sector alert lowered.", fi = "Alueen valmiutta laskettu."},
	&"THANKS": {en = "Thank you for your cooperation.", fi = "Kiitos yhteistyöstänne."},
	&"RETURNING": {en = "Assignment complete. Returning.", fi = "Tehtävä suoritettu. Palataan."},
}
