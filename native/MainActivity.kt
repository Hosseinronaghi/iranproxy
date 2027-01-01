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
                "sshCorePath" -> result.success(File(applicationInfo.nativeLibraryDir,"libsingbox.so").path)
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
                    intent.putExtra("classic",call.argument<Boolean>("classic")==true)
                    intent.putExtra("mappedDns",call.argument<Boolean>("mappedDns")==true)
                    pending=Pair(intent,result)
                    val request=VpnService.prepare(this)
                    if(request!=null)startActivityForResult(request,401) else launch(true)
                }
                "stop" -> {
                    pending?.second?.error("cancelled","Cancelled",null)
                    pending=null
                    Tunnel.requestStop(result)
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
        // Access to the service and method-channel results stays on the main looper.
        private var current:Tunnel?=null
        fun requestStop(result:MethodChannel.Result){
            if(stopping){stopWaiters.add(result);return}
            stopping=true
            running=false
            stopWaiters.add(result)
            val service=current
            if(service!=null) service.shutdown()
            else if(reply==null) finishStop(true)
            // A service being launched will see stopping in onStartCommand.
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
    // Track the default network as seen by this excluded UID. Never pin the
    // VPN to itself. Do not restart the engine on a signal-strength update.
    private val mainThread = Handler(Looper.getMainLooper())
    private var physical: Network? = null
    private var watching = false
    private val settle = Runnable {
        if(watching && running && !closing && !stopping) {
            val cm = getSystemService(ConnectivityManager::class.java)
            val active = cm.activeNetwork
            val caps = active?.let { cm.getNetworkCapabilities(it) }
            val next = active?.takeIf {
                caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                    && !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
            }
            if(next != physical) {
                val ok = runCatching { setUnderlyingNetworks(next?.let { arrayOf(it) }) }.getOrDefault(false)
                if(ok) physical = next
            }
        }
    }
    private val monitor = object : ConnectivityManager.NetworkCallback() {
        private fun refresh() {
            if(!watching || closing || stopping) return
            mainThread.removeCallbacks(settle)
            mainThread.postDelayed(settle, 250)
        }
        override fun onAvailable(network:Network) = refresh()
        override fun onLost(network:Network) = refresh()
        override fun onCapabilitiesChanged(network:Network, caps:NetworkCapabilities) {
            if(network != physical || !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) refresh()
        }
    }
    private fun watchPhysicalNetwork() {
        if(closing || stopping || !running || watching) return
        watching = runCatching {
            getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(monitor, mainThread)
        }.isSuccess
        if(watching) settle.run()
    }
    private val worker=Executors.newSingleThreadScheduledExecutor()
    private var device:ParcelFileDescriptor?=null
    private var heldRoute:ParcelFileDescriptor?=null
    private var core:java.lang.Process?=null
    private var started=false
    @Volatile private var closing=false
    override fun onCreate(){
        super.onCreate()
        current=this
    }
    override fun onStartCommand(i:Intent?,flags:Int,id:Int):Int{
        if(stopping||closing||i==null||i.action=="stop"||!i.hasExtra("json")){
            shutdown()
            return START_NOT_STICKY
        }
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
                    catch(e:java.io.IOException){Thread.sleep(if(step <= 8) 20L else 100L)}
                }
                check(ready&&proc.isAlive&&!closing&&!stopping)
                val classic=i.getBooleanExtra("classic",false)
                val mapped=!classic && i.getBooleanExtra("mappedDns",false)
                val mtu=if(classic) 1400 else 1280
                val resolver=if(mapped) "198.18.0.2" else "1.1.1.1"
                val builder=Builder().setSession("IranProxy").setMtu(mtu)
                    .addAddress("10.71.0.1",30).addAddress("fd00:71::1",126)
                    .addRoute("0.0.0.0",0).addRoute("::",0).addDnsServer(resolver)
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
                // Use a dedicated test range outside the VPN client subnet.
                // Hand names to SOCKS without a public UDP resolver round trip.
                val mapping=if(mapped) "mapdns:\n  address: $resolver\n  port: 53\n  network: 198.19.0.0\n  netmask: 255.255.0.0\n  cache-size: 8192\n" else ""
                file.writeText("tunnel:\n  mtu: $mtu\nsocks5:\n  address: 127.0.0.1\n  port: $port\n  udp: 'udp'\n  udp-address: 127.0.0.1\n  username: 'iran'\n  password: '$password'\n$mapping")
                started=TProxyService.TProxyStartService(file.path,fd.fd)
                // Poll actual readiness instead of charging a fixed delay to every start.
                val deadline=SystemClock.elapsedRealtime()+1500
                while(started && proc.isAlive && !closing && !stopping &&
                      !TProxyService.TProxyIsRunning() && SystemClock.elapsedRealtime()<deadline) {
                    Thread.sleep(15)
                }
                check(started&&TProxyService.TProxyIsRunning()&&proc.isAlive&&!closing&&!stopping)
                blocked=false
                running=true
                if(classic) mainThread.post { watchPhysicalNetwork() }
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
                        }else mainThread.post { shutdown() }
                    }
                },1,1,java.util.concurrent.TimeUnit.SECONDS)
            }catch(e:Throwable){mainThread.post { shutdown() }}
        }
        return START_NOT_STICKY
    }
    override fun onRevoke(){ mainThread.post { shutdown() } }
    private var destroyed=false
    private var cleaned:Boolean?=null
    private fun finishIfReady(){
        val ok=cleaned ?: return
        if(!destroyed || current!==this) return
        current=null
        finishStop(ok)
    }
    // Android can keep the service bound while the VPN descriptor is open.
    // Release the tunnel before waiting for onDestroy, on every stop path.
    private fun shutdown(){
        if(closing) return
        closing=true
        stopping=true
        running=false
        complete(false)
        mainThread.removeCallbacks(settle)
        if(watching) {
            watching=false
            runCatching { getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(monitor) }
        }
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
            mainThread.post {
                cleaned=ok
                finishIfReady()
            }
        }
        worker.shutdown()
        if(!destroyed) stopSelf()
    }
    override fun onDestroy(){
        destroyed=true
        shutdown()
        super.onDestroy()
        finishIfReady()
    }
}
