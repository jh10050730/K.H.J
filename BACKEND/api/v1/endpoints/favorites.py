"""ERD의 Favorite 테이블: 사용자가 자주 쓰는 건조기를 즐겨찾기한다."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from auth.auth_session import get_current_user
from database.connection import Create_db
from models.devices import Devices
from models.favorite import Favorite
from models.users import Users
from Schemas.subscribe_schema import user_want_device
from services.devices import device_view

router_favorites = APIRouter()


@router_favorites.get("/api/v1/favorites", summary="내 즐겨찾기 건조기 목록")
def list_favorites(db: Session = Depends(Create_db), user: Users = Depends(get_current_user)):
    devices = db.scalars(select(Devices).join(Favorite, Favorite.device_id == Devices.device_id)
                         .where(Favorite.user_id == user.user_id).order_by(Devices.device_id)).all()
    return [device_view(db, device) for device in devices]


def add_favorite(device_id: str, db: Session, user: Users) -> dict:
    if db.get(Devices, device_id) is None:
        raise HTTPException(404, "장치가 존재하지 않습니다.")
    if db.get(Favorite, (device_id, user.user_id)) is not None:
        return {"success": False, "message": "이미 즐겨찾기에 추가된 건조기입니다."}
    db.add(Favorite(device_id=device_id, user_id=user.user_id))
    db.commit()
    return {"success": True, "message": "즐겨찾기 추가 완료"}


@router_favorites.post("/api/v1/favorites", summary="건조기 즐겨찾기 추가")
def create_favorite(body: user_want_device, db: Session = Depends(Create_db),
                    user: Users = Depends(get_current_user)):
    return add_favorite(body.device_id, db, user)


@router_favorites.post("/api/v1/faverite", summary="건조기 즐겨찾기 추가 (Notion 명세 경로)")
def create_favorite_spec_path(body: user_want_device, db: Session = Depends(Create_db),
                              user: Users = Depends(get_current_user)):
    return add_favorite(body.device_id, db, user)


@router_favorites.delete("/api/v1/favorites/{device_id}", summary="건조기 즐겨찾기 삭제")
def delete_favorite(device_id: str, db: Session = Depends(Create_db), user: Users = Depends(get_current_user)):
    favorite = db.get(Favorite, (device_id, user.user_id))
    if favorite is None:
        return {"success": False, "message": "즐겨찾기에 없는 건조기입니다."}
    db.delete(favorite)
    db.commit()
    return {"success": True, "message": "즐겨찾기 삭제 완료"}
