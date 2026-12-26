package com.dailyritual.personal;
import android.app.*;
import android.media.*;
import android.os.*;
import android.content.*;
import android.net.Uri;
import android.webkit.*;
import android.graphics.Color;
import android.view.*;
import android.util.AtomicFile;
import android.security.keystore.*;
import java.nio.charset.StandardCharsets;
import java.io.*;
import java.net.*;
import java.security.*;
import java.util.*;
import java.util.concurrent.*;
import java.time.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import org.json.*;

public class MainActivity extends Activity {
 ValueCallback<Uri[]> photoCallback;
 WebView web; AtomicFile state; String exporting,mode;
 final ExecutorService pool=Executors.newFixedThreadPool(4);
 static final String origin="https://appassets.androidplatform.net/";
 static final String[] hp={"android.permission.health.READ_EXERCISE","android.permission.health.READ_DISTANCE","android.permission.health.READ_SLEEP"};
 static final Set<String> hosts=new HashSet<>(Arrays.asList("personal.connectapi.garmin.com","www.googleapis.com","www.youtube.com","mcp.coros.com","mcpus.coros.com","mcpeu.coros.com","mcpcn.coros.com"));
 @Override public void onCreate(Bundle b){
  super.onCreate(b);
  if("androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE".equals(getIntent().getAction())||Intent.ACTION_VIEW_PERMISSION_USAGE.equals(getIntent().getAction())){
   new AlertDialog.Builder(this).setTitle("VitaDay 健康資料").setMessage("僅於你點同步時讀取近 30 天跑步、里程與睡眠，在本機呈現趨勢及配速建議。不提供給廣告商。可從 Health Connect 撤銷授權。").setPositiveButton("完成",(d,w)->finish()).setOnCancelListener(d->finish()).show();return;
  }
  state=new AtomicFile(new File(getFilesDir(),"mobile.json"));
  web=new WebView(this);web.setBackgroundColor(Color.rgb(12,14,28));setContentView(web);
  if(Build.VERSION.SDK_INT>=30)web.setOnApplyWindowInsetsListener((v,in)->{
   android.graphics.Insets m=in.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
   v.setPadding(m.left,m.top,m.right,m.bottom);return in;
  });
  WebSettings s=web.getSettings();
  s.setUserAgentString(s.getUserAgentString()+" VitaDay/1.26 (+https://github.com/JescalLin/VitaDay-iOS)");
  s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(false);
  web.setWebChromeClient(new WebChromeClient(){
   @Override public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params){
    if(photoCallback!=null || !Arrays.asList(params.getAcceptTypes()).contains("image/*"))return false;
    try{
     startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE),42);
     photoCallback=callback;return true;
    }catch(ActivityNotFoundException e){return false;}
   }
  });
  // Only the top-level locally bundled page gets this port, never a player frame.
  web.setWebViewClient(new WebViewClient(){
   public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){
    if(!r.isForMainFrame())return false;
    if(r.hasGesture())open(r.getUrl());return true;
   }
   public void onPageFinished(WebView v,String url){
    if(!origin.equals(url)&&!"about:blank".equals(url))return;
    WebMessagePort[] ports=web.createWebMessageChannel();
    ports[0].setWebMessageCallback(new WebMessagePort.WebMessageCallback(){
     public void onMessage(WebMessagePort port,WebMessage msg){handle(msg.getData());}
    });
    web.postWebMessage(new WebMessage("vita-init",new WebMessagePort[]{ports[1]}),Uri.parse(origin));
   }
  });
  try{web.loadDataWithBaseURL(origin,read(getAssets().open("Vita.html")),"text/html","UTF-8",origin);}catch(Exception e){toast("無法讀取畫面");}
 }
 void open(Uri u){
  String h=u.getHost();
  if("https".equals(u.getScheme())&&h!=null&&(h.equals("coros.com")||h.endsWith(".coros.com")||h.equals("developer.garmin.com")||h.equals("www.youtube.com")||h.equals("youtu.be"))){
   try{startActivity(new Intent(Intent.ACTION_VIEW,u));}catch(Exception ex){toast("請先安裝瀏覽器");}
  }
 }
 void js(String script){runOnUiThread(()->{if(web!=null&&!isDestroyed())web.evaluateJavascript(script,null);});}
 void toast(String s){js("toast("+JSONObject.quote(s)+")");}
 void reply(String k,Object r,String error){
  js("response("+JSONObject.quote(k)+","+(r instanceof JSONObject?r.toString():JSONObject.quote(String.valueOf(r)))+","+JSONObject.quote(error)+")");
 }
 static String read(InputStream in)throws Exception{
  return new String(readBytes(in,25000000),"UTF-8");
 }
 static byte[] readBytes(InputStream in,int limit)throws Exception{
  try(InputStream stream=in;ByteArrayOutputStream out=new ByteArrayOutputStream()){
   byte[] buf=new byte[16384];int n;
   while((n=stream.read(buf))!=-1){out.write(buf,0,n);if(out.size()>limit)throw new IOException();}
   return out.toByteArray();
  }
 }
 static String enc(byte[] b){return android.util.Base64.encodeToString(b,11);}
 static byte[] dec(String b){return android.util.Base64.decode(b,11);}
 static String random(){byte[] b=new byte[48];new SecureRandom().nextBytes(b);return enc(b);}
 String secret(JSONObject m)throws Exception{
  String n=m.getString("name");if(!n.equals("coros")&&!n.equals("garmin")&&!n.equals("openai"))throw new IOException();
  KeyStore ks=KeyStore.getInstance("AndroidKeyStore");ks.load(null);String alias="vitaday.watch.v1";
  if(!ks.containsAlias(alias)){
   KeyGenerator gen=KeyGenerator.getInstance("AES","AndroidKeyStore");
   gen.init(new KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
    .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());gen.generateKey();
  }
  Key key=ks.getKey(alias,null);Cipher c=Cipher.getInstance("AES/GCM/NoPadding");SharedPreferences p=getSharedPreferences("link",0);
  if(m.has("value")){
   c.init(Cipher.ENCRYPT_MODE,key);String val=m.getString("value");
   SharedPreferences.Editor edit=p.edit();
   if(val.isEmpty())edit.remove(n);
   else edit.putString(n,enc(c.getIV())+"."+enc(c.doFinal(val.getBytes("UTF-8"))));
   if(!edit.commit())throw new IOException();
   return "";
  }
  String stored=p.getString(n,"");if(stored.isEmpty())return "";
  String[] both=stored.split("\\.");c.init(Cipher.DECRYPT_MODE,key,new GCMParameterSpec(128,dec(both[0])));
  return new String(c.doFinal(dec(both[1])),"UTF-8");
 }
 // Keep the coach key outside the generic bridge, backups and request payloads.
 String coachKey(JSONObject m)throws Exception{
  JSONObject item=new JSONObject().put("name","openai");
  if(m.has("value")){
   String key=m.getString("value");
   if(!key.isEmpty()&&!key.matches("sk-[A-Za-z0-9_-]{8,509}"))throw new IOException();
   secret(new JSONObject().put("name","openai").put("value",key));
  }
  return secret(item);
 }
 JSONObject askCoach(String body)throws Exception{
  String key=coachKey(new JSONObject());
  JSONObject result=new JSONObject();
  if(key.isEmpty())return result.put("status",0);
  byte[] payload=body.getBytes("UTF-8");
  if(payload.length>64000)throw new IOException();
  HttpURLConnection c=(HttpURLConnection)new URL("https://api.openai.com/v1/responses").openConnection();
  try{
   c.setInstanceFollowRedirects(false);c.setUseCaches(false);
   c.setConnectTimeout(12000);c.setReadTimeout(70000);
   c.setRequestMethod("POST");c.setDoOutput(true);
   c.setRequestProperty("Authorization","Bearer "+key);
   c.setRequestProperty("Content-Type","application/json");
   c.setFixedLengthStreamingMode(payload.length);
   try(OutputStream out=c.getOutputStream()){out.write(payload);}
   int status=c.getResponseCode();
   if(status==200)result.put("body",new String(readBytes(c.getInputStream(),512000),"UTF-8"));
   return result.put("status",status);
  }finally{c.disconnect();}
 }
 // Decode a bounded thumbnail without passing watch credentials or raw web content to the UI.
 static String downloadMedia(String address,boolean fit)throws Exception{
  URL url=new URL(address);
  final int limit=8*1024*1024;
  for(int hop=0;hop<=3;hop++){
   String host=url.getHost().toLowerCase(Locale.ROOT);
   if(!"https".equalsIgnoreCase(url.getProtocol()) || url.getUserInfo()!=null ||
      (url.getPort()!=-1 && url.getPort()!=443) || !host.matches("[a-z0-9.-]+\\.[a-z0-9-]*[a-z]") ||
      host.endsWith(".local") || host.endsWith(".localhost"))throw new IOException();
   HttpURLConnection c=(HttpURLConnection)url.openConnection();
   try{
    c.setInstanceFollowRedirects(false);
    c.setUseCaches(false);
    c.setConnectTimeout(8000);
    c.setReadTimeout(10000);
    c.setRequestProperty("Accept",fit?"*/*":"image/*");
    int status=c.getResponseCode();
    if(status==301 || status==302 || status==303 || status==307 || status==308){
     url=new URL(url,c.getHeaderField("Location"));
     continue;
    }
    if(status!=200 || c.getContentLengthLong()>limit)throw new IOException();
    byte[] raw=readBytes(c.getInputStream(),limit);
    if(fit){
     if(raw.length<=12 || (!(raw[8]=='.' && raw[9]=='F' && raw[10]=='I' && raw[11]=='T') &&
       !(raw[0]=='P' && raw[1]=='K' && raw[2]==3 && raw[3]==4)))throw new IOException();
     return android.util.Base64.encodeToString(raw,android.util.Base64.NO_WRAP);
    }
    android.graphics.ImageDecoder.Source src=android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(raw));
    android.graphics.Bitmap image=android.graphics.ImageDecoder.decodeBitmap(src,(decoder,info,source)->{
     int w=info.getSize().getWidth(),h=info.getSize().getHeight();
     if(w<=0 || h<=0 || (long)w*h>50000000L)throw new IllegalArgumentException();
     decoder.setAllocator(android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE);
     float scale=Math.min(1f,640f/Math.max(w,h));
     decoder.setTargetSize(Math.max(1,Math.round(w*scale)),Math.max(1,Math.round(h*scale)));
    });
    ByteArrayOutputStream data=new ByteArrayOutputStream();
    try{
     if(!image.compress(android.graphics.Bitmap.CompressFormat.PNG,100,data))throw new IOException();
     return "data:image/png;base64,"+android.util.Base64.encodeToString(data.toByteArray(),android.util.Base64.NO_WRAP);
    }finally{image.recycle();}
   }finally{c.disconnect();}
  }
  throw new IOException();
 }
 JSONObject net(JSONObject m)throws Exception{
  URL u=new URL(m.getString("url"));
  if(!"https".equals(u.getProtocol())||!hosts.contains(u.getHost())||u.getPort()!=-1||u.getUserInfo()!=null)throw new IOException();
  HttpURLConnection c=(HttpURLConnection)u.openConnection();c.setConnectTimeout(12000);c.setReadTimeout(30000);c.setInstanceFollowRedirects(false);c.setUseCaches(false);
  try{
   c.setRequestMethod(m.optString("method","GET"));
   JSONObject h=m.optJSONObject("headers");
   if(h!=null)for(Iterator<String> i=h.keys();i.hasNext();){String k=i.next();if(Arrays.asList("Authorization","Accept","Content-Type","X-Poll-Token","Mcp-Session-Id","MCP-Protocol-Version").contains(k))c.setRequestProperty(k,h.getString(k));}
   String b=m.optString("body","");if(!b.isEmpty()){c.setDoOutput(true);try(OutputStream out=c.getOutputStream()){out.write(b.getBytes("UTF-8"));}}
   int code=c.getResponseCode();
   if("personal.connectapi.garmin.com".equals(u.getHost()) && u.getPath().startsWith("/download-service/files/activity/")){
    String body=code==200?android.util.Base64.encodeToString(readBytes(c.getInputStream(),8*1024*1024),android.util.Base64.NO_WRAP):"";
    return new JSONObject().put("status",code).put("body",body);
   }
   return new JSONObject().put("status",code).put("location",c.getHeaderField("Location")).put("session",c.getHeaderField("Mcp-Session-Id")).put("body",code>=300?"":read(c.getInputStream()));
  }finally{c.disconnect();}
 }
 WebView preview;
 String previewKey="";
 void dismissPreview(){
  if(preview==null)return;
  WebView v=preview;preview=null;previewKey="";
  v.stopLoading();
  if(v.getParent() instanceof ViewGroup)((ViewGroup)v.getParent()).removeView(v);
  v.destroy();
 }
 void readList(String list,String k){
  dismissPreview();
  try{
   if(!list.matches("[a-zA-Z0-9_-]{12,110}"))throw new IOException();
   String html=read(getAssets().open("Playlist.html")).replace("__VITA_LIST__",list);
   WebView p=new WebView(this);preview=p;previewKey=k;
   p.setWebViewClient(new WebViewClient(){
    public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return r.isForMainFrame();}
   });
   WebSettings settings=p.getSettings();
   settings.setJavaScriptEnabled(true);settings.setAllowFileAccess(false);settings.setAllowContentAccess(false);
   float scale=getResources().getDisplayMetrics().density;
   int width=Math.round(Math.min(480,Math.max(215,web.getWidth()/scale-64))*scale);
   addContentView(p,new android.widget.FrameLayout.LayoutParams(width,Math.max(Math.round(202*scale),width*9/16),Gravity.CENTER));
   String base="https://com.dailyritual.personal/";
   p.loadDataWithBaseURL(base,html,"text/html","UTF-8",base);
   p.postDelayed(new Runnable(){
    int tries=0;
    public void run(){
     if(preview!=p||isDestroyed())return;
     if(++tries>36){dismissPreview();reply(k,"","未取得播放清單");return;}
     p.evaluateJavascript("typeof readPlaylist==='function'?readPlaylist():''",result->{
      if(preview!=p)return;
      if(result!=null&&result.length()>12&&result.length()<120000&&result.startsWith("\"")&&result.endsWith("\"")){
       String ids=result.substring(1,result.length()-1);
       if(ids.matches("[a-zA-Z0-9_,\\-]+")){dismissPreview();reply(k,ids,"");return;}
      }
      p.postDelayed(this,500);
     });
    }
   },500);
  }catch(Exception e){dismissPreview();reply(k,"","無法開啟預覽");}
 }
 // The foreground service outlives the WebView. It receives only short PCM
 // loops, never a URL or user file. Explicit stop releases the audio device.
 static java.lang.ref.WeakReference<MainActivity> beatUI=new java.lang.ref.WeakReference<>(null);
 public static final class BeatService extends Service {
  private static final int ID=180;
  private static final String CHANNEL="running_cadence";
  private static int rate;
  private AudioTrack track;
  private final BroadcastReceiver unplug=new BroadcastReceiver(){
   public void onReceive(Context context, Intent intent){finishBeat();}
  };
  @Override public IBinder onBind(Intent i){return null;}
  @Override public void onCreate(){
   super.onCreate();
   getSystemService(NotificationManager.class).createNotificationChannel(
     new NotificationChannel(CHANNEL,"跑步步頻器",NotificationManager.IMPORTANCE_LOW));
   IntentFilter f=new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY);
   if(Build.VERSION.SDK_INT>=33)registerReceiver(unplug,f,Context.RECEIVER_NOT_EXPORTED);
   else registerReceiver(unplug,f);
  }
  private Notification notice(int spm){
   PendingIntent open=PendingIntent.getActivity(this,0,new Intent(this,MainActivity.class)
      .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP|Intent.FLAG_ACTIVITY_CLEAR_TOP),PendingIntent.FLAG_IMMUTABLE);
   PendingIntent stop=PendingIntent.getService(this,1,new Intent(this,BeatService.class)
      .setAction("stop"),PendingIntent.FLAG_IMMUTABLE);
   return new Notification.Builder(this,CHANNEL)
     .setSmallIcon(android.R.drawable.ic_media_play).setContentTitle("VITA 步頻器")
     .setContentText(spm+" 步／分").setContentIntent(open).setOnlyAlertOnce(true)
     .setOngoing(true).setCategory(Notification.CATEGORY_TRANSPORT)
     .addAction(new Notification.Action.Builder(android.R.drawable.ic_media_pause,"停止",stop).build()).build();
  }
  private void releaseTrack(){
   if(track!=null){track.release();track=null;}
   rate=0;
  }
  private void finishBeat(){releaseTrack();stopForeground(STOP_FOREGROUND_REMOVE);stopSelf();}
  @Override public int onStartCommand(Intent i,int flags,int id){
   if(i==null||"stop".equals(i.getAction())){finishBeat();return START_NOT_STICKY;}
   String k=i.getStringExtra("key");
   MainActivity ui=beatUI.get();
   try{
    int spm=i.getIntExtra("spm",0);
    byte[] wav=i.getByteArrayExtra("wave");
    if(spm<60||spm>240||wav==null||wav.length!=44+2*Math.round(5760000.0/spm))throw new IllegalArgumentException();
    startForeground(ID,notice(spm));
    int bytes=wav.length-44;
    releaseTrack();
    track=new AudioTrack.Builder()
     .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
       .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
     .setAudioFormat(new AudioFormat.Builder().setSampleRate(24000)
       .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
     .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(bytes).build();
    short[] pcm=new short[bytes/2];
    java.nio.ByteBuffer.wrap(wav,44,bytes).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(pcm);
    if(track.write(pcm,0,pcm.length)!=pcm.length || track.setLoopPoints(0,pcm.length,-1)!=AudioTrack.SUCCESS)
     throw new IllegalStateException();
    track.play();
    rate=spm;
    if(ui!=null)ui.reply(k,rate,"");
   }catch(Exception e){
    finishBeat();
    if(ui!=null)ui.reply(k,"","無法播放步頻音，請重新開始");
   }
   return START_NOT_STICKY;
  }
  @Override public void onDestroy(){
   unregisterReceiver(unplug);releaseTrack();
   MainActivity ui=beatUI.get();if(ui!=null)ui.js("if(typeof cadenceState==='function')cadenceState(0)");
   super.onDestroy();
  }
 }
 @Override protected void onResume(){
  super.onResume();beatUI=new java.lang.ref.WeakReference<>(this);
  if(web!=null)js("if(typeof cadenceState==='function')cadenceState("+BeatService.rate+")");
 }
 void changeCadence(JSONObject m,String k){
  try{
   int spm=m.getInt("spm");
   Intent intent=new Intent(this,BeatService.class);
   if(spm==0){stopService(intent);reply(k,0,"");return;}
   String encoded=m.getString("wave");
   if(encoded.length()>260000)throw new IllegalArgumentException();
   byte[] wave=android.util.Base64.decode(encoded,android.util.Base64.DEFAULT);
   startForegroundService(intent.putExtra("spm",spm).putExtra("key",k).putExtra("wave",wave));
   if(Build.VERSION.SDK_INT>=33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=0 &&
      !getSharedPreferences("beat",0).getBoolean("asked",false)){
    getSharedPreferences("beat",0).edit().putBoolean("asked",true).apply();
    requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"},45);
   }
  }catch(Exception e){reply(k,"","請在 App 前景啟動步頻器");}
 }
 void handle(String input){
  try{
   JSONObject m=new JSONObject(input);String a=m.getString("action"),k=m.optString("key");
   switch(a){
    case "beatStatus":js("cadenceState("+BeatService.rate+")");break;
    case "cadence":changeCadence(m,k);break;
    case "playlist": readList(m.getString("list"),k);break;
    case "cancelPlaylist":{String old=previewKey;dismissPreview();if(!old.isEmpty())reply(old,"","已取消");break;}
    case "ready":
     String prior=state.getBaseFile().exists()?new JSONObject(new String(state.readFully(),"UTF-8")).toString():"{}";
     js("boot("+prior+")");break;
    case "save":{
     byte[] bytes=m.getString("text").getBytes("UTF-8");FileOutputStream out=state.startWrite();
     try{out.write(bytes);state.finishWrite(out);}catch(Exception e){state.failWrite(out);throw e;}break;}
    case "fitData": case "shoePhoto":pool.execute(()->{try{reply(k,downloadMedia(m.getString("url"),a.equals("fitData")),"");}catch(Exception e){reply(k,"",a.equals("fitData")?"無法取得 FIT":"無法取得跑鞋圖片");}});break;
    case "net":pool.execute(()->{try{reply(k,net(m),"");}catch(Exception e){reply(k,"","無法連線");}});break;
    case "pkce":{String v=random();reply(k,new JSONObject().put("verifier",v).put("challenge",enc(MessageDigest.getInstance("SHA-256").digest(v.getBytes("UTF-8")))).put("state",random()),"");break;}
    case "coachKey":
     try{reply(k,coachKey(m).isEmpty()?"off":"on","");}catch(Exception e){reply(k,"","無法存取教練金鑰");}break;
    case "coachAsk":
     pool.execute(()->{try{reply(k,askCoach(m.getString("body")),"");}catch(Exception e){reply(k,"","無法連線至 OpenAI");}});break;
    case "secret":
     if(!Arrays.asList("coros","garmin").contains(m.optString("name"))){reply(k,"","不支援的項目");break;}
     reply(k,secret(m),"");break;
    case "open":open(Uri.parse(m.getString("url")));break;
    case "exit":finish();break;
    case "export":exporting=m.getString("text");startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/json").putExtra(Intent.EXTRA_TITLE,"VitaDay-Courses.json"),40);break;
    case "file":mode=m.getString("mode");startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE),41);break;
    case "health":
     if(Build.VERSION.SDK_INT<34){toast("Health Connect 讀取需 Android 14 以上。仍可直接連結手錶。");break;}
     if(Arrays.stream(hp).anyMatch(p->checkSelfPermission(p)!=0))requestPermissions(hp,44);else new HealthReader(this).sync();break;
   }
  }catch(Exception e){toast("資料讀取或儲存失敗");}
 }
 @Override public void onRequestPermissionsResult(int r,String[] p,int[] g){super.onRequestPermissionsResult(r,p,g);if(r==44&&Build.VERSION.SDK_INT>=34){if(Arrays.stream(hp).allMatch(x->checkSelfPermission(x)==0))new HealthReader(this).sync();else toast("需要授權運動、距離和睡眠資料。");}}
 @Override protected void onActivityResult(int r,int result,Intent intent){
  super.onActivityResult(r,result,intent);
  if(r==42 && photoCallback!=null){
   Uri u=result==RESULT_OK && intent!=null?intent.getData():null;
   photoCallback.onReceiveValue(u!=null && "content".equals(u.getScheme())?new Uri[]{u}:null);
   photoCallback=null;return;
  }
  if(result!=RESULT_OK||intent==null||intent.getData()==null)return;
  try{
   if(r==40&&exporting!=null){try(OutputStream out=getContentResolver().openOutputStream(intent.getData())){out.write(exporting.getBytes("UTF-8"));}toast("課表已匯出");}
   if(r==41)js("fromFile("+JSONObject.quote(mode)+","+JSONObject.quote(read(getContentResolver().openInputStream(intent.getData())))+")");
  }catch(Exception e){toast("檔案讀寫失敗");}
 }
 @Override public void onBackPressed(){if(web!=null)js("nativeBack()");else super.onBackPressed();}
 @Override protected void onDestroy(){dismissPreview();pool.shutdownNow();if(web!=null)web.destroy();super.onDestroy();}
}
