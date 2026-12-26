package com.dailyritual.personal;

import android.health.connect.*;
import android.health.connect.datatypes.*;
import android.os.OutcomeReceiver;
import java.time.*;
import java.util.*;
import java.util.function.Consumer;
import org.json.*;

final class HealthReader {
 private final MainActivity app;
 private final HealthConnectManager manager;
 private final TimeRangeFilter range=new TimeInstantRangeFilter.Builder().setStartTime(LocalDate.now().minusDays(29).atStartOfDay(ZoneId.systemDefault()).toInstant()).setEndTime(Instant.now()).build();
 HealthReader(MainActivity a){app=a;manager=a.getSystemService(HealthConnectManager.class);}
 void sync(){
  if(manager==null){app.toast("請先啟用 Health Connect");return;}
  app.toast("正在讀取 Health Connect…");
  read(SleepSessionRecord.class,new ArrayList<>(),-1L,sleep->
   read(ExerciseSessionRecord.class,new ArrayList<>(),-1L,runs->
    read(DistanceRecord.class,new ArrayList<>(),-1L,dist->finish(sleep,runs,dist))));
 }
 private <T extends android.health.connect.datatypes.Record> void read(Class<T> type,ArrayList<T> all,long token,Consumer<ArrayList<T>> done){
  try{
   ReadRecordsRequestUsingFilters.Builder<T> b=new ReadRecordsRequestUsingFilters.Builder<>(type).setTimeRangeFilter(range).setPageSize(1000);
   if(token!=-1)b.setPageToken(token);
   manager.readRecords(b.build(),app.pool,new OutcomeReceiver<ReadRecordsResponse<T>,HealthConnectException>(){
    public void onResult(ReadRecordsResponse<T> page){
     all.addAll(page.getRecords());
     if(page.getNextPageToken()!=-1&&all.size()<100000)read(type,all,page.getNextPageToken(),done);
     else done.accept(all);
    }
    public void onError(HealthConnectException error){app.toast("讀取失敗，請檢查 Health Connect 權限。");}
   });
  }catch(Exception e){app.toast("請檢查系統的 Health Connect 更新與授權。");}
 }
 static String day(Instant instant){return instant.atZone(ZoneId.systemDefault()).toLocalDate().toString();}
 private void finish(List<SleepSessionRecord> sleep,List<ExerciseSessionRecord> runs,List<DistanceRecord> dist){
  try{
   JSONObject days=new JSONObject(),items=new JSONObject(),out=new JSONObject();
   for(SleepSessionRecord s:sleep){
    String d=day(s.getEndTime());long min=Duration.between(s.getStartTime(),s.getEndTime()).toMinutes();
    for(SleepSessionRecord.Stage st:s.getStages()){
     int type=st.getType();
     if(type==1||type==3||type==7)min-=Duration.between(st.getStartTime(),st.getEndTime()).toMinutes();
    }
    if(min>0&&(!days.has(d)||min>days.getJSONObject(d).getLong("sleep")))days.put(d,new JSONObject().put("sleep",min));
   }
   for(ExerciseSessionRecord s:runs){
    int t=s.getExerciseType();
    if(t!=ExerciseSessionType.EXERCISE_SESSION_TYPE_RUNNING&&t!=ExerciseSessionType.EXERCISE_SESSION_TYPE_RUNNING_TREADMILL)continue;
    double m=0;
    for(DistanceRecord r:dist)if(r.getMetadata().getDataOrigin().getPackageName().equals(s.getMetadata().getDataOrigin().getPackageName())&&!r.getStartTime().isBefore(s.getStartTime().minusSeconds(1))&&!r.getEndTime().isAfter(s.getEndTime().plusSeconds(1)))m+=r.getDistance().getInMeters();
    if(m>0)items.put("h"+s.getStartTime().getEpochSecond(),new JSONObject().put("day",day(s.getStartTime())).put("run",true).put("km",m/1000).put("sec",Duration.between(s.getStartTime(),s.getEndTime()).getSeconds()));
   }
   out.put("activities",items).put("daily",days);
   app.js("refresh({health:"+out+"})");app.toast("已讀取 "+items.length()+" 筆跑步、"+days.length()+" 晚睡眠");
  }catch(Exception e){app.toast("部分資料無法處理");}
 }
}
