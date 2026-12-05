/**
 * K.H.J 인증 메일 중계 (Google Apps Script 웹 앱)
 *
 * Render 무료 플랜은 SMTP 포트가 막혀 있어서, 백엔드가 HTTPS로 이 웹 앱을 호출하면
 * 웹 앱을 배포한 Gmail 계정으로 인증번호 메일을 보낸다. 무료 Gmail은 하루 100통까지.
 *
 * 설정
 * 1. script.google.com → 새 프로젝트 → 이 코드를 붙여 넣고 저장
 * 2. 프로젝트 설정 → 스크립트 속성 → RELAY_SECRET = 긴 무작위 문자열
 * 3. 배포 → 새 배포 → 유형 "웹 앱", 실행 사용자 "나", 액세스 권한 "모든 사용자" → 권한 승인
 * 4. 웹 앱 URL(https://script.google.com/macros/s/.../exec)을 백엔드 MAIL_RELAY_URL에,
 *    RELAY_SECRET 값을 MAIL_RELAY_SECRET에 넣는다.
 *
 * 비밀값이 새더라도 6자리 인증번호 메일만 보낼 수 있도록 본문은 여기서 만든다.
 * 문구는 백엔드 auth/auth_email.py 의 verification_mail()과 같게 유지한다.
 *
 * 코드를 바꾼 뒤에는 배포 → 배포 관리 → (연필) → 버전: 새 버전 → 배포 로 다시 배포한다.
 * 이렇게 하면 웹 앱 URL(MAIL_RELAY_URL)이 그대로 유지된다.
 */
var SENDER_NAME = 'K.H.J';
var ACCENT = '#9443F9';
var LIFETIME_MINUTES = 5;
var PURPOSE_TEXT = {signup: '회원가입', reset: '비밀번호 찾기', admin_login: '관리자 로그인'};

function buildMail(code, purpose) {
  var what = PURPOSE_TEXT[purpose] || '이메일 확인';
  var subject = '[K.H.J] ' + what + ' 인증번호: ' + code;
  var text = [
    '안녕하세요, K.H.J 기숙사 건조기 알림입니다.',
    '',
    what + '을 위한 이메일 인증번호를 알려 드려요.',
    '',
    '    인증번호: ' + code,
    '',
    '앱의 인증번호 입력 칸에 위 6자리 숫자를 입력해 주세요.',
    '인증번호는 ' + LIFETIME_MINUTES + '분 동안만 쓸 수 있어요. 시간이 지났다면 앱에서 다시 요청해 주세요.',
    '',
    '직접 요청하지 않았다면 이 메일은 무시해 주세요. 다른 사람이 이메일 주소를 잘못 입력했을 수 있어요.',
    '',
    'K.H.J 팀 드림',
    '이 메일은 발신 전용이라 답장을 받을 수 없어요.'
  ].join('\n');
  // 숫자 사이 간격은 letter-spacing으로만 준다. 공백 문자를 넣으면 복사할 때 함께 붙는다.
  var html =
    '<!DOCTYPE html><html lang="ko"><body style="margin:0;padding:0;background:#f4f4f7;">' +
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f4f7;padding:32px 12px;"><tr><td align="center">' +
    '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#ffffff;border-radius:16px;overflow:hidden;font-family:Apple SD Gothic Neo,Malgun Gothic,sans-serif;color:#111111;">' +
    '<tr><td style="background:' + ACCENT + ';padding:22px 28px;color:#ffffff;font-size:22px;font-weight:700;letter-spacing:1px;">K.H.J</td></tr>' +
    '<tr><td style="padding:28px 28px 8px;">' +
    '<p style="margin:0 0 6px;font-size:13px;color:' + ACCENT + ';font-weight:700;">기숙사 건조기 알림</p>' +
    '<p style="margin:0 0 18px;font-size:20px;font-weight:700;line-height:1.4;">' + what + ' 인증번호를 알려 드려요</p>' +
    '<p style="margin:0 0 20px;font-size:15px;line-height:1.6;color:#444444;">앱의 인증번호 입력 칸에 아래 6자리 숫자를 입력해 주세요.</p>' +
    '<div style="background:#f3ecfe;border:1px solid #d9c2fc;border-radius:12px;padding:18px 0;text-align:center;font-size:32px;font-weight:700;letter-spacing:10px;text-indent:10px;color:#3d1477;">' + code + '</div>' +
    '<p style="margin:18px 0 0;font-size:14px;line-height:1.6;color:#444444;">인증번호는 <b>' + LIFETIME_MINUTES + '분</b> 동안만 쓸 수 있어요. 시간이 지났다면 앱에서 다시 요청해 주세요.</p>' +
    '</td></tr>' +
    '<tr><td style="padding:20px 28px 26px;"><p style="margin:0;padding-top:16px;border-top:1px solid #eeeeee;font-size:12px;line-height:1.6;color:#888888;">' +
    '직접 요청하지 않았다면 이 메일은 무시해 주세요. 다른 사람이 이메일 주소를 잘못 입력했을 수 있어요.<br>이 메일은 발신 전용이라 답장을 받을 수 없어요.</p></td></tr>' +
    '</table><p style="margin:14px 0 0;font-size:11px;color:#aaaaaa;font-family:sans-serif;">K.H.J 팀</p>' +
    '</td></tr></table></body></html>';
  return {subject: subject, text: text, html: html};
}

function doPost(e) {
  try {
    var data = JSON.parse(e.postData.contents);
    var secret = PropertiesService.getScriptProperties().getProperty('RELAY_SECRET');
    if (!secret || typeof data.secret !== 'string' || !sameText(data.secret, secret)) {
      return reply(false, 'forbidden');
    }
    if (typeof data.to !== 'string' || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(data.to) || data.to.length > 254) {
      return reply(false, 'bad recipient');
    }
    if (typeof data.code !== 'string' || !/^[0-9]{6}$/.test(data.code)) {
      return reply(false, 'bad code');
    }
    if (MailApp.getRemainingDailyQuota() < 1) {
      return reply(false, 'daily quota exceeded');
    }
    // purpose는 정해진 값만 쓴다(그 밖의 값은 '이메일 확인' 문구).
    var purpose = PURPOSE_TEXT.hasOwnProperty(data.purpose) ? data.purpose : 'other';
    var mail = buildMail(data.code, purpose);
    MailApp.sendEmail(data.to, mail.subject, mail.text, {name: SENDER_NAME, htmlBody: mail.html});
    return reply(true);
  } catch (err) {
    return reply(false, 'error');
  }
}

function sameText(a, b) {
  if (a.length !== b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function reply(ok, error) {
  var body = ok ? {ok: true} : {ok: false, error: error};
  return ContentService.createTextOutput(JSON.stringify(body)).setMimeType(ContentService.MimeType.JSON);
}
