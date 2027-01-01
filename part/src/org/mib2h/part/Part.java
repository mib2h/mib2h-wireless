package org.mib2h.part;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.FileReader;
import org.osgi.framework.BundleActivator;
import org.osgi.framework.BundleContext;
import org.osgi.framework.ServiceReference;

/** Our own part of the unit's menu program, started from the unit's list of parts (bundles.properties), on every brand.
 *  Nothing in here may hold up or end the menu: start() only starts a thread, and everything is caught.
 *  The unit's Java is 1.4: no string "+", no class literals, no autoboxing. */
public final class Part implements BundleActivator, Runnable {
    static final String LOG = "/tmp/mib2h-part.log";
    static final String PHONES = "org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration";
    static final String CARPLAY = "org.dsi.ifc.carplay.DSICarplay";
    /** The wireless phone's name while it is there. For now only the tests write it. */
    static final String PHONE = "/tmp/mib2h-part.phone";
    private BundleContext context;
    private volatile boolean stopped;

    public void start(BundleContext c) {
        try {
            context = c;
            log("started");
            Thread t = new Thread(this, "mib2h-part");
            t.setDaemon(true);
            t.setPriority(Thread.MIN_PRIORITY);
            t.start();
        } catch (Throwable e) {
            fault("start", e);
        }
    }

    public void stop(BundleContext c) {
        stopped = true;
    }

    public void run() {
        Phones phones = new Phones(context);
        Look carplay = new Look();
        String before = "";
        int faults = 0;
        for (int i = 0; !stopped && faults < 5; i++) {
            try {
                if (i < 60 && i % 5 == 0) {
                    String now = list(PHONES).concat(list(CARPLAY));
                    if (!now.equals(before)) {
                        before = now;
                        log(now);
                    }
                }
                String phone = firstLine(PHONE);
                if (phone != null) carplay.come(context);
                phones.phone(phone);
                if (carplay.tick()) phones.state(Phones.STARTED);
                if (phone == null) carplay.go();
            } catch (Throwable e) {
                faults++;
                fault("run", e);
            }
            try {
                Thread.sleep(2000L);
            } catch (InterruptedException e) {
                return;
            }
        }
    }

    /** The first line of a small file, null when there is none. */
    static String firstLine(String path) {
        if (!new File(path).canRead()) return null;
        try {
            BufferedReader r = new BufferedReader(new FileReader(path));
            try {
                String l = r.readLine();
                return l == null || l.trim().length() == 0 ? null : l.trim();
            } finally {
                r.close();
            }
        } catch (Exception e) {
            return null;
        }
    }

    private String list(String name) throws Exception {
        StringBuffer b = new StringBuffer(name.substring(name.lastIndexOf('.') + 1)).append(':');
        ServiceReference[] r = context.getServiceReferences(name, null);
        for (int i = 0; r != null && i < r.length; i++) {
            Object s = context.getService(r[i]);
            b.append(" [").append(r[i].getProperty("DEVICE_NAME")).append(' ').append(r[i].getProperty("DEVICE_INSTANCE"))
             .append(' ').append(s == null ? "none" : s.getClass().getName()).append(']');
            context.ungetService(r[i]);
        }
        return b.append(r == null || r.length == 0 ? " none; " : "; ").toString();
    }

    static void fault(String where, Throwable e) {
        log(new StringBuffer("FAULT in ").append(where).append(": ").append(e).toString());
    }

    static synchronized void log(String text) {
        try {
            FileOutputStream f = new FileOutputStream(LOG, true);
            try {
                f.write(new StringBuffer().append(System.currentTimeMillis() / 1000L).append(' ').append(text).append('\n').toString().getBytes());
            } finally {
                f.close();
            }
        } catch (Throwable e) {
            // no log is no reason to stop
        }
    }
}
