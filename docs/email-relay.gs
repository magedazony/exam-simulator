/**
 * Email relay for Qarar Simulator (Google Apps Script).
 * Sends the site's account emails (confirm email, reset password) from your Gmail,
 * because the free Render plan blocks outgoing SMTP.
 *
 * Set up (once, about 5 minutes):
 * 1. Open https://script.google.com while signed in to the Gmail you want to send from, and click "New project".
 * 2. Delete the sample code, paste this whole file, and save.
 * 3. Project Settings (gear) → Script properties → Add property:
 *      name  SECRET
 *      value a long random text (at least 16 characters). Keep it private.
 * 4. Deploy → New deployment → type "Web app".
 *      Execute as: Me.   Who has access: Anyone.   Deploy, then allow the permissions Google asks for.
 * 5. Copy the Web app URL (it ends in /exec).
 * 6. In Render → exam-simulator → Environment set:
 *      MAIL_MODE=webhook
 *      MAIL_WEBHOOK_URL=<the /exec URL>
 *      MAIL_WEBHOOK_SECRET=<the same SECRET>
 *    and save (the service restarts).
 * A free Gmail account can send to about 100 recipients a day this way.
 */
function doPost(e) {
  var out = function (obj) { return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON); };
  try {
    var data = JSON.parse(e.postData.contents);
    var secret = PropertiesService.getScriptProperties().getProperty('SECRET');
    if (!secret || data.secret !== secret) return out({ ok: false, error: 'forbidden' });
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(String(data.to || ''))) return out({ ok: false, error: 'bad recipient' });
    MailApp.sendEmail({ to: data.to, subject: String(data.subject || '').slice(0, 200), body: String(data.text || ''), name: 'Qarar Simulator' });
    return out({ ok: true, remaining: MailApp.getRemainingDailyQuota() });
  } catch (err) {
    return out({ ok: false, error: String(err) });
  }
}
