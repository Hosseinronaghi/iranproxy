import java.io.*;
import java.net.*;
import javax.net.ssl.HttpsURLConnection;
public class ReadSite {
  public static void main(String[] args) throws Exception {
    for(String addr : new String[]{"https://one.one.one.one/cdn-cgi/trace", "https://dns.google/"}) {
      long start=System.currentTimeMillis();
      try {
        URL url=new URL(addr);
        InetAddress[] ips=InetAddress.getAllByName(url.getHost());
        System.out.println("QA external DNS "+url.getHost()+" "+ips[0].getHostAddress());
        HttpsURLConnection c=(HttpsURLConnection)url.openConnection(Proxy.NO_PROXY);
        c.setConnectTimeout(8000);
        c.setReadTimeout(8000);
        c.setInstanceFollowRedirects(false);
        c.setRequestProperty("Connection","close");
        int status=c.getResponseCode();
        int n=0;
        try(InputStream is=c.getInputStream()){
          byte[] buf=new byte[4096];
          int r;while((r=is.read(buf))>0 && n<131072)n+=r;
        }
        c.disconnect();
        if(status!=200 || n<50)throw new IOException("status "+status+" bytes "+n);
        System.out.println("QA verified HTTPS "+url.getHost()+" status "+status+" bytes "+n+" time "+(System.currentTimeMillis()-start)+"ms");
        return;
      } catch(Exception e) { System.out.println("QA "+addr+" "+e); }
    }
    throw new IOException("No verified public response");
  }
}
