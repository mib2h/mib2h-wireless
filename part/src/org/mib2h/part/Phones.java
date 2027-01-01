package org.mib2h.part;

import java.util.Hashtable;
import org.dsi.ifc.base.DSIListener;
import org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration;
import org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegrationListener;
import org.dsi.ifc.smartphoneintegration.Device;
import org.osgi.framework.BundleContext;
import org.osgi.framework.ServiceReference;
import org.osgi.framework.ServiceRegistration;

/** The phone list the menu sees: everything of the factory's phone service, and our wireless phone added to it.
 *  Put in front of the factory's service when the first wireless phone comes, and left there until the unit restarts: a menu that
 *  loses a phone service does not go back to the one it had before. Without a wireless phone the factory's service is never touched. */
final class Phones implements DSISmartphoneIntegration, DSISmartphoneIntegrationListener {
    static final int OUR_ID = 0x5743;
    static final int WLAN = 2;              // Constants.CONNECTIONTYPE_WLAN
    static final int CARPLAY_VERIFIED = 4;  // Constants.CONNECTIONMETHOD_CARPLAYVERIFIED
    static final int DISCONNECTED = 0, CONNECTED = 1, STARTED = 2;
    /** One fixed address, so the menu knows the wireless phone again; it is nobody's. */
    static final String ADDRESS = "02:4D:49:42:32:48";

    private final BundleContext context;
    private DSISmartphoneIntegration factory;
    private DSISmartphoneIntegrationListener menu;
    private Device[] theirs = new Device[0];
    private int valid = 1;
    private String name;
    private ServiceReference factoryAt;
    private ServiceRegistration here;

    Phones(BundleContext c) {
        context = c;
    }

    /** Our phone is there (its name), or gone (null). Asked every two seconds. */
    void phone(String n) throws Exception {
        boolean news = n == null ? name != null : !n.equals(name);
        if (news) {
            synchronized (this) { name = n; }
            Part.log(n == null ? "wireless phone gone" : "wireless phone there");
        }
        if (n != null) inFront();
        if (news) publish();
        if (news && n == null) state(DISCONNECTED);
    }

    /** The menu takes the phone service that came last, and the factory's comes only when the menu's phone section starts. So ours
     *  goes in when the factory's is there, and again should the factory's ever come anew. */
    private void inFront() throws Exception {
        ServiceReference[] r = context.getServiceReferences(Part.PHONES, null);
        ServiceReference f = null;
        for (int i = 0; r != null && i < r.length; i++) if (r[i].getProperty("MIB2H") == null) f = r[i];
        if (f == null || f == factoryAt) return;
        factoryAt = f;
        if (here != null) here.unregister();
        factory = (DSISmartphoneIntegration) context.getService(f);
        Hashtable p = new Hashtable();
        p.put("DEVICE_NAME", Part.PHONES);
        p.put("DEVICE_INSTANCE", new Integer(0));
        p.put("MIB2H", "1");
        Part.log("going in front of the factory's phone service");
        here = context.registerService(Part.PHONES, this, p);
    }

    void state(int s) {
        DSISmartphoneIntegrationListener m = menu;
        if (m == null) return;
        Part.log("state ".concat(String.valueOf(s)));
        m.updateDeviceConnectionState(OUR_ID, s, CARPLAY_VERIFIED, 1);
    }

    private void publish() {
        DSISmartphoneIntegrationListener m;
        Device[] out;
        synchronized (this) {
            m = menu;
            int n = theirs.length;
            out = new Device[name == null ? n : n + 1];
            System.arraycopy(theirs, 0, out, 0, n);
            if (name != null) out[n] = new Device(OUR_ID, name, WLAN, ADDRESS, CARPLAY_VERIFIED);
        }
        if (m == null) return;
        Part.log("list of ".concat(String.valueOf(out.length)));
        m.updateDiscoveredDevices(out, name == null ? valid : 1);
    }

    private synchronized DSIListener take(String how, DSIListener l) {
        Part.log(new StringBuffer(how).append(' ').append(l == null ? "nobody" : l.getClass().getName()).toString());
        if (!(l instanceof DSISmartphoneIntegrationListener)) return l;
        menu = (DSISmartphoneIntegrationListener) l;
        return this;
    }

    // what the menu asks
    public void setNotification(int[] a, DSIListener l) {
        DSIListener us = take("the menu listens (list):", l);
        if (factory != null) factory.setNotification(a, us);
        publish();
    }
    public void setNotification(int a, DSIListener l) {
        DSIListener us = take("the menu listens (".concat(String.valueOf(a)).concat("):"), l);
        if (factory != null) factory.setNotification(a, us);
        publish();
    }
    public void setNotification(DSIListener l) {
        DSIListener us = take("the menu listens (all):", l);
        if (factory != null) factory.setNotification(us);
        publish();
    }
    public void clearNotification(int[] a, DSIListener l) { if (factory != null) factory.clearNotification(a, l == menu ? this : l); }
    public void clearNotification(int a, DSIListener l) { if (factory != null) factory.clearNotification(a, l == menu ? this : l); }
    public void clearNotification(DSIListener l) { if (factory != null) factory.clearNotification(l == menu ? this : l); }
    public void connectDevice(int id, int method) {
        Part.log(new StringBuffer("connect ").append(id == OUR_ID ? "ours" : "theirs").append(" method ").append(method).toString());
        if (id != OUR_ID) { if (factory != null) factory.connectDevice(id, method); return; }
        state(CONNECTED);   // the menu now starts CarPlay; only "started" after that makes the phone the active one (Part.run)
    }
    public void disconnectDevice(int id) {
        Part.log(id == OUR_ID ? "disconnect ours" : "disconnect theirs");
        if (id != OUR_ID) { if (factory != null) factory.disconnectDevice(id); return; }
        state(DISCONNECTED);
    }
    public void requestFactorySettings(int mode) { if (factory != null) factory.requestFactorySettings(mode); }
    public void requestAppConnectContextActive(boolean on) { if (factory != null) factory.requestAppConnectContextActive(on); }

    // what the factory's service tells
    public void updateDiscoveredDevices(Device[] list, int v) {
        synchronized (this) { theirs = list == null ? new Device[0] : list; valid = v; }
        publish();
    }
    public void updateDeviceConnectionState(int id, int s, int method, int v) { if (menu != null) menu.updateDeviceConnectionState(id, s, method, v); }
    public void responseFactorySettings(int mode, boolean ok) { if (menu != null) menu.responseFactorySettings(mode, ok); }
    public void updateSWaPStatus(int s, int v) { if (menu != null) menu.updateSWaPStatus(s, v); }
    public void updateUSBResetActive(boolean on, int v) { if (menu != null) menu.updateUSBResetActive(on, v); }
    public void updateAppConnectContextRequested(boolean on, int v) { if (menu != null) menu.updateAppConnectContextRequested(on, v); }
    public void asyncException(int code, String text, int request) { if (menu != null) menu.asyncException(code, text, request); }
}
