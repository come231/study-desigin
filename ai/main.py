"""Private demo service. Only accept the caller identity from trusted headers."""
from datetime import datetime, timezone
import os, secrets
import httpx
from fastapi import FastAPI, Header, HTTPException, Depends
from pydantic import BaseModel, Field, ConfigDict, model_validator
from engine import Engine, Knowledge, read, events

SECRET=os.environ['SERVICE_TOKEN']
if len(SECRET)<16:raise RuntimeError('SERVICE_TOKEN must contain at least 16 characters')
def auth(x_service_token:str=Header(default=''),x_user_id:str=Header(default='')):
    if not secrets.compare_digest(x_service_token.encode(),SECRET.encode()) or not x_user_id.isdigit():
        raise HTTPException(401,'Invalid internal credentials')
app=FastAPI(docs_url=None,redoc_url=None,openapi_url=None)
pre='/internal/ai'
engine=Engine(read('resources.json'),events(),datetime(2026,10,11,tzinfo=timezone.utc))
knowledge=Knowledge(read('knowledge.json'))
class Input(BaseModel):
    model_config=ConfigDict(extra='forbid')
class Behavior(Input):
    resourceId:str
    type:str
    at:datetime
    value:float=1
    @model_validator(mode='after')
    def aware(self):
        if self.at.tzinfo is None:raise ValueError('expected time zone')
        return self
class Rec(Input):
    scene:str='HOME'
    limit:int=Field(default=30,ge=1,le=100)
    modelVersion:str
    configVersion:str
    weights:dict[str,float]
    profile:dict
    recent:list[Behavior]=Field(max_length=300)
    excludeIds:list[str]=Field(default_factory=list)
@app.get('/health')
def health():return {'status':'ok','encoder':engine.enc.label,'version':'demo-1'}
def wrap(data):return {'code':0,'message':'ok','data':data}
@app.post(pre+'/recommend',dependencies=[Depends(auth)])
def recommend(body:Rec):
    if body.modelVersion!='demo-1':raise HTTPException(409,'Version unavailable')
    weights=[body.weights.get(k,-1) for k in ('cf','content','semantic')]
    if min(weights)<0 or abs(sum(weights)-1)>1e-6:raise HTTPException(422,'Invalid weights')
    manual={t['tagId']:t['weight'] for t in body.profile.get('interests',[])}
    rows=[e.model_dump(mode='json') for e in body.recent]
    routes=engine.routes(rows,datetime.now(timezone.utc),manual,body.profile.get('goal',''),body.excludeIds)
    ranked=engine.rank(routes,weights,body.limit)
    return wrap(dict(modelVersion=body.modelVersion,configVersion=body.configVersion,list=ranked,encoder=engine.enc.label))
