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
 */
var SUBJECT = 'J.H.Y-이메일 인증번호';
var SENDER_NAME = 'K.H.J';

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
    MailApp.sendEmail(data.to, SUBJECT, '인증 번호는 ' + data.code + ' 입니다.', {name: SENDER_NAME});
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
