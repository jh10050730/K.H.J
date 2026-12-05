from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_admin import get_admin
from database.connection import Create_db
from models.notice import Notice
from models.users import Users
from Schemas.application import NoticeCreate, NoticePatch
from services.common import iso, uid, utcnow

router_notices = APIRouter()


# 공지 사진: 앱이 줄여서(긴 변 1280px 안팎) 올린다. 넉넉히 3MB까지 받는다.
MAX_IMAGE_BYTES = 3 * 1024 * 1024
_IMAGE_SIGNATURES = (
    (bytes.fromhex("ffd8ff"), "image/jpeg"),
    (bytes.fromhex("89504e470d0a1a0a"), "image/png"),
    (b"GIF87a", "image/gif"),
    (b"GIF89a", "image/gif"),
)


def image_type_of(data: bytes) -> str | None:
    """파일 앞부분으로 사진 형식을 알아낸다. 사진이 아니면 None."""
    for signature, kind in _IMAGE_SIGNATURES:
        if data.startswith(signature):
            return kind
    if len(data) > 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return None


def notice_view(row):
    # image_url은 사진이 바뀔 때마다 달라진다(?v=수정 시각). 앱은 이 주소로 캐시한다.
    image_url = (f"/api/v1/notices/{uid(row.id)}/image?v={int(row.updated_at.timestamp() * 1000)}"
                 if row.image_type else None)
    return {"id": uid(row.id), "title": row.title, "content": row.content, "pinned": row.pinned,
            "image_url": image_url, "created_at": iso(row.created_at), "updated_at": iso(row.updated_at)}


def _notice_or_404(db: Session, notice_id: UUID) -> Notice:
    row = db.get(Notice, notice_id.bytes)
    if row is None:
        raise HTTPException(404, "공지사항이 존재하지 않습니다.")
    return row


@router_notices.get("/api/v1/admin/notices", dependencies=[Depends(get_admin)])
@router_notices.get("/api/v1/notices")
def notices(limit: int = Query(50, ge=1, le=100), offset: int = Query(0, ge=0),
            pinned: bool | None = Query(None, description="true면 홈에 띄우는 고정 공지만"),
            db: Session = Depends(Create_db)):
    query = select(Notice)
    if pinned is not None:
        query = query.where(Notice.pinned.is_(pinned))
    return [notice_view(row) for row in db.scalars(query.order_by(
        Notice.pinned.desc(), Notice.created_at.desc(), Notice.id.desc()).offset(offset).limit(limit))]


@router_notices.get("/api/v1/notices/{notice_id}")
def notice_detail(notice_id: UUID, db: Session = Depends(Create_db)):
    row = db.get(Notice, notice_id.bytes)
    if row is None:
        raise HTTPException(404, "공지사항이 존재하지 않습니다.")
    return notice_view(row)


_IMAGE_RESPONSE = {200: {"description": "공지 사진 파일(JPG·PNG·GIF·WEBP)",
                         "content": {"image/*": {"schema": {"type": "string", "format": "binary"}}}}}


@router_notices.get("/api/v1/notices/{notice_id}/image", responses=_IMAGE_RESPONSE, response_class=Response)
def notice_image(notice_id: UUID, db: Session = Depends(Create_db)):
    row = _notice_or_404(db, notice_id)
    if not row.image_type or not row.image:
        raise HTTPException(404, "공지 사진이 없습니다.")
    # 주소에 수정 시각(?v=)이 붙어 사진이 바뀌면 주소도 바뀐다. 그래서 오래 캐시해도 된다.
    return Response(row.image, media_type=row.image_type,
                    headers={"Cache-Control": "public, max-age=604800, immutable"})


@router_notices.put("/api/v1/admin/notices/{notice_id}/image", dependencies=[Depends(get_admin)],
                    openapi_extra={"requestBody": {"required": True, "content": {
                        "image/*": {"schema": {"type": "string", "format": "binary"}}}}})
async def put_notice_image(notice_id: UUID, request: Request, db: Session = Depends(Create_db)):
    """사진 파일을 요청 본문 그대로(바이트) 받는다. 공지 하나에 사진 한 장, 다시 올리면 바뀐다."""
    row = _notice_or_404(db, notice_id)
    data = await request.body()
    if not data:
        raise HTTPException(422, "사진 파일이 비어 있어요.")
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(413, "사진이 너무 커요. 3MB 이하로 올려 주세요.")
    kind = image_type_of(data)
    if kind is None:
        raise HTTPException(415, "JPG, PNG, GIF, WEBP 사진만 올릴 수 있어요.")
    row.image, row.image_type, row.updated_at = data, kind, utcnow()
    db.commit()
    return notice_view(row)


@router_notices.delete("/api/v1/admin/notices/{notice_id}/image", dependencies=[Depends(get_admin)])
def delete_notice_image(notice_id: UUID, db: Session = Depends(Create_db)):
    row = _notice_or_404(db, notice_id)
    row.image, row.image_type, row.updated_at = None, None, utcnow()
    db.commit()
    return notice_view(row)


@router_notices.post("/api/v1/admin/notices")
def create_notice(data: NoticeCreate, db: Session = Depends(Create_db), admin: Users = Depends(get_admin)):
    now = utcnow()
    row = Notice(**data.model_dump(), author_id=admin.user_id, created_at=now, updated_at=now)
    db.add(row)
    db.commit()
    return notice_view(row)


@router_notices.patch("/api/v1/admin/notices/{notice_id}")
def edit_notice(notice_id: UUID, data: NoticePatch, db: Session = Depends(Create_db), admin: Users = Depends(get_admin)):
    row = db.get(Notice, notice_id.bytes)
    if row is None:
        raise HTTPException(404, "공지사항이 존재하지 않습니다.")
    for name, value in data.model_dump(exclude_none=True).items():
        setattr(row, name, value)
    row.updated_at = utcnow()
    db.commit()
    return notice_view(row)


@router_notices.delete("/api/v1/admin/notices/{notice_id}", dependencies=[Depends(get_admin)])
def delete_notice(notice_id: UUID, db: Session = Depends(Create_db)):
    row = db.get(Notice, notice_id.bytes)
    if row is None:
        raise HTTPException(404, "공지사항이 존재하지 않습니다.")
    db.delete(row)
    db.commit()
    return {"success": True}

