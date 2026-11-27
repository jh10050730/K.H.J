from fastapi import APIRouter, Depends, Request, Response
from sqlalchemy.orm import Session
from auth.auth_session import get_current_user
from auth.auth_session import delete_session
from auth.auth_session import request_session_id
from database.connection import Create_db
#--------------------------------------------------

#라우터 선언
router_logout = APIRouter()

#로그아웃 함수
@router_logout.post("/api/v1/logout", dependencies=[Depends(get_current_user)])
def logout(request: Request, response: Response, db: Session = Depends(Create_db)):
    delete_session(request_session_id(request), db)

    response.delete_cookie(
        key="session_id",
        path="/"
    )
    response.delete_cookie(key="Session_id", path="/")

    return {
        "message": "로그아웃되었습니다."
    }
