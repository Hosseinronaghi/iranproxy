package org.iranproxy.iranproxy

import android.app.*
import android.content.Intent
import android.net.VpnService
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.*
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.Socket
import java.net.InetSocketAddress
import java.util.concurrent.Executors
import hev.htproxy.TProxyService

class MainActivity: FlutterFragmentActivity() {
    private var pending: Pair<Intent,MethodChannel.Result>? = null
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"org.iranproxy/tunnel").setMethodCallHandler { call, result ->
            when(call.method){
                "apps", "checkApps" -> {
                    // Query only launchable apps when the user opens the picker.
                    val packages=call.argument<List<String>>("packages").orEmpty()
                    Thread {
                        try {
                            val pm=applicationContext.packageManager
                            if(call.method=="checkApps"){
                                val ok=packages.all { it!=packageName && pm.getApplicationInfo(it,0).enabled }
                                runOnUiThread { result.success(ok) }
                            } else {
                                val launch=Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                                val apps=pm.queryIntentActivities(launch,0)
                                    .filter { it.activityInfo.packageName!=packageName }
                                    .distinctBy { it.activityInfo.packageName }
                                    .map { mapOf("id" to it.activityInfo.packageName,
                                        "name" to it.loadLabel(pm).toString().take(100)) }
                                    .sortedBy { it["name"]?.lowercase() }
                                runOnUiThread { result.success(apps) }
                            }
                        } catch(e:Exception) {
                            runOnUiThread { result.error("packages","Application unavailable",null) }
                        }
                    }.start()
                }
                "network" -> {
                    val cm=getSystemService(ConnectivityManager::class.java)
                    val caps=cm.getNetworkCapabilities(cm.activeNetwork)
                    result.success(when {
                        caps==null -> "other"
                        caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                        caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                        caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
                        else -> "other"
                    })
                }
                "vpnSettings" -> {
                    try { startActivity(Intent(android.provider.Settings.ACTION_VPN_SETTINGS)); result.success(null) }
                    catch(e:Exception){ result.error("settings","Unavailable",null) }
                }
                "start" -> {
                    if((call.argument<String>("json")?.toByteArray()?.size ?: 0)>450000){ result.error("size","Too large",null);return@setMethodCallHandler }

                    if(pending!=null || Tunnel.running || Tunnel.stopping || Tunnel.reply!=null){ result.error("busy","Busy",null);return@setMethodCallHandler }
                    val intent=Intent(this,Tunnel::class.java)
                    for(key in listOf("json","password","exclude")) intent.putExtra(key,call.argument<String>(key))
                    intent.putExtra("port",call.argument<Int>("port")!!)
                    intent.putExtra("kill",call.argument<Boolean>("kill")==true)
                    intent.putExtra("allow", call.argument<Boolean>("allow")==true)
                    intent.putExtra("xray",call.argument<Boolean>("xray")!!)
                    pending=Pair(intent,result)
                    val request=VpnService.prepare(this)
                    if(request!=null)startActivityForResult(request,401) else launch(true)
                }
                "stop" -> {
                    pending?.second?.error("cancelled","Cancelled",null)
                    pending=null
                    Tunnel.requestStop(this,result)
                }
                "stats" -> result.success(when { !Tunnel.running -> null; Tunnel.blocked -> listOf(-1L,0L,0L,0L); else -> TProxyService.TProxyGetStats().toList() })
                else -> result.notImplemented()
            }
        }
    }
    private fun launch(ok:Boolean){
        val (intent,reply)=pending?:return
        pending=null
        if(!ok){reply.error("denied","VPN",null);return}
        Tunnel.reply=reply
        try {startForegroundService(intent)} catch(e:Exception){Tunnel.complete(false)}
    }
    override fun onActivityResult(code:Int,res:Int,data:Intent?){
        super.onActivityResult(code,res,data)
        if(code==401)launch(res==Activity.RESULT_OK)
    }
}

class Tunnel:VpnService(){
    companion object{
        @Volatile var blocked=false
        @Volatile var running=false
        @Volatile var stopping=false
        private val stopWaiters=mutableListOf<MethodChannel.Result>()
        fun requestStop(context:android.content.Context,result:MethodChannel.Result){
            if(stopping){stopWaiters.add(result);return}
            stopping=true
            running=false
            stopWaiters.add(result)
            if(!context.stopService(Intent(context,Tunnel::class.java)))finishStop(true)
        }
        fun finishStop(ok:Boolean){
            running=false
            stopping=false
            val callbacks=stopWaiters.toList()
            stopWaiters.clear()
            for(cb in callbacks){
                if(ok)cb.success(null) else cb.error("stop","Stop failed",null)
            }
        }
        var reply:MethodChannel.Result?=null
        fun complete(ok:Boolean){
            Handler(Looper.getMainLooper()).post{
                val r=reply
                reply=null
                if(ok && !stopping && running)r?.success(null) else r?.error("failed","VPN failed",null)
            }
        }
    }
    private var physical: Network? = null
    private val monitor=object:ConnectivityManager.NetworkCallback(){
        override fun onCapabilitiesChanged(network:Network, caps:NetworkCapabilities) {
            if(!closing && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN) && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                physical=network
                setUnderlyingNetworks(arrayOf(network))
            }
        }
        override fun onLost(network:Network){
            if(!closing && physical==network){ physical=null; setUnderlyingNetworks(null) }
        }
    }
    private val worker=Executors.newSingleThreadScheduledExecutor()
    private var device:ParcelFileDescriptor?=null
    private var heldRoute:ParcelFileDescriptor?=null
    private var core:java.lang.Process?=null
    private var started=false
    @Volatile private var closing=false
    override fun onStartCommand(i:Intent?,flags:Int,id:Int):Int{
        if(stopping||i==null||i.action=="stop"||!i.hasExtra("json")){stopping=true;running=false;closing=true;stopSelf();return START_NOT_STICKY}
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("vpn","IranProxy",NotificationManager.IMPORTANCE_LOW))
        val stop=PendingIntent.getService(this,1,Intent(this,Tunnel::class.java).setAction("stop"),PendingIntent.FLAG_IMMUTABLE)
        startForeground(42,Notification.Builder(this,"vpn").setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentTitle("IranProxy VPN").setOngoing(true).addAction(Notification.Action.Builder(null,"Disconnect",stop).build()).build())
        worker.execute{
            try{
                val x=i.getBooleanExtra("xray",false)
                val bin=File(applicationInfo.nativeLibraryDir,if(x)"libxray.so" else "libsingbox.so")
                val args=if(x)listOf("run","-c","stdin:","-format","json") else listOf("run","-c","stdin")
                val proc=ProcessBuilder(listOf(bin.path)+args).directory(cacheDir).redirectErrorStream(true)
                    .redirectOutput(File("/dev/null")).start()
                core=proc
                proc.outputStream.bufferedWriter().use{it.write(i.getStringExtra("json")!!)}
                val port=i.getIntExtra("port",0)
                var ready=false
                for(step in 1..80){
                    check(proc.isAlive&&!closing)
                    try{Socket().use{it.connect(InetSocketAddress("127.0.0.1",port),150)
                        it.soTimeout=700
                        it.getOutputStream().write(byteArrayOf(5,1,2))
                        check(it.getInputStream().read()==5 && it.getInputStream().read()==2)};ready=true;break}
                    catch(e:java.io.IOException){Thread.sleep(100)}
                }
                check(ready&&proc.isAlive&&!closing&&!stopping)
                val builder=Builder().setSession("IranProxy").setMtu(1400)
                    .addAddress("10.71.0.1",30).addAddress("fd00:71::1",126)
                    .addRoute("0.0.0.0",0).addRoute("::",0).addDnsServer("1.1.1.1")
                val allow=i.getBooleanExtra("allow",false)
                if(!allow)builder.addDisallowedApplication(packageName)
                var count=0
                for(pkg in i.getStringExtra("exclude").orEmpty().split(',').map{it.trim()}.distinct()){
                    if(pkg.isNotBlank()&&pkg!=packageName){
                        if(allow)builder.addAllowedApplication(pkg) else builder.addDisallowedApplication(pkg)
                        count++
                    }
                }
                check(!allow||count>0)
                val fd=checkNotNull(builder.establish())
                device=fd
                if(i.getBooleanExtra("kill",false))heldRoute=ParcelFileDescriptor.dup(fd.fileDescriptor)
                val file=File(cacheDir,"tunnel.yml")
                val password=i.getStringExtra("password")!!
                file.writeText("tunnel:\n  mtu: 1400\nsocks5:\n  address: 127.0.0.1\n  port: $port\n  udp: 'udp'\n  username: 'iran'\n  password: '$password'\n")
                started=TProxyService.TProxyStartService(file.path,fd.fd)
                Thread.sleep(350)
                check(started&&TProxyService.TProxyIsRunning()&&proc.isAlive&&!closing&&!stopping)
                getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(monitor)
                check(!closing&&!stopping)
                blocked=false
                running=true
                complete(true)
                worker.scheduleWithFixedDelay({
                    if(!closing&&!stopping&&!blocked&&(!proc.isAlive||!TProxyService.TProxyIsRunning())){
                        if(i.getBooleanExtra("kill",false)){
                            // Keep the VpnService file descriptor and default routes alive.
                            blocked=true
                            if(started)runCatching { TProxyService.TProxyStopService(); started=false }
                            runCatching { proc.destroy() }
                            if(!closing&&!stopping)runCatching {
                                getSystemService(NotificationManager::class.java).notify(42,
                                    Notification.Builder(this,"vpn").setSmallIcon(android.R.drawable.ic_lock_lock)
                                    .setContentTitle("IranProxy • Traffic blocked").setOngoing(true)
                                    .addAction(Notification.Action.Builder(null,"Disconnect",stop).build()).build())
                            }
                        }else stopSelf()
                    }
                },1,1,java.util.concurrent.TimeUnit.SECONDS)
            }catch(e:Throwable){complete(false);stopSelf()}
        }
        return START_NOT_STICKY
    }
    override fun onRevoke(){closing=true;stopping=true;running=false;stopSelf()}
    override fun onDestroy(){
        closing=true
        stopping=true
        running=false
        complete(false)
        runCatching { getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(monitor) }
        worker.execute{
            var ok=true
            if(started)runCatching { TProxyService.TProxyStopService() }.onFailure { ok=false }
            runCatching { heldRoute?.close() }.onFailure { ok=false }
            runCatching { device?.close() }.onFailure { ok=false }
            runCatching {
                core?.let { p ->
                    p.destroy()
                    if(!p.waitFor(1,java.util.concurrent.TimeUnit.SECONDS)){
                        p.destroyForcibly()
                        if(!p.waitFor(2,java.util.concurrent.TimeUnit.SECONDS))ok=false
                    }
                }
            }.onFailure { ok=false }
            runCatching { File(cacheDir,"tunnel.yml").delete() }
            Handler(Looper.getMainLooper()).post { finishStop(ok) }
        }
        worker.shutdown()
        super.onDestroy()
    }
}
