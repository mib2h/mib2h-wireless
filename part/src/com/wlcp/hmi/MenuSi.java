/* SPDX-License-Identifier: GPL-3.0-or-later */
package com.wlcp.hmi;

import java.util.Hashtable;
import org.dsi.ifc.base.DSIListener;
import org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration;
import org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegrationListener;
import org.dsi.ifc.smartphoneintegration.Device;
import org.mib2h.part.Part;
import org.osgi.framework.BundleContext;
import org.osgi.framework.ServiceReference;
import org.osgi.framework.ServiceRegistration;

/** chrzanowy's SiPort for the Audi and Porsche menu: the phone list the menu sees, everything of the factory's phone service and our
 *  wireless phone added to it (WlRuntime does the adding).
 *  Put in front of the factory's service when the first wireless phone comes, and left there until the unit restarts: a menu that loses
 *  a phone service does not go back to the one it had before. Without a wireless phone the factory's service is never touched. */
final class MenuSi implements SiPort, DSISmartphoneIntegration, DSISmartphoneIntegrationListener {
    static final String SI = "org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegration";
    static final String SIL = "org.dsi.ifc.smartphoneintegration.DSISmartphoneIntegrationListener";
    static final int DISCONNECTED = 0, CONNECTED = 1, STARTED = 2;

    private final BundleContext context;
    private volatile CallFilter asked, told;        // WlRuntime's two looks: at what the menu asks, at what the factory tells
    private volatile DSISmartphoneIntegration factory;
    private volatile DSISmartphoneIntegrationListener menu;
    private volatile Device[] list = new Device[0]; // what the menu should see now
    private volatile int valid = 1;
    private volatile boolean wanted;                // a wireless phone was listed: our service has to be in front
    private boolean starts;                         // "connected" was said, "started" not yet
    private ServiceReference factoryAt;
    private ServiceRegistration here;

    MenuSi(BundleContext c) {
        context = c;
    }

    static Hashtable ours(String name) {
        Hashtable p = new Hashtable();
        p.put("DEVICE_NAME", name);
        p.put("DEVICE_INSTANCE", new Integer(0));
        p.put("MIB2H", "1");
        return p;
    }

    /** The factory's service of this name, null when it has none now. */
    static ServiceReference factory(BundleContext c, String name) throws Exception {
        ServiceReference[] r = c.getServiceReferences(name, null);
        for (int i = 0; r != null && i < r.length; i++) if (r[i] != null && r[i].getProperty("MIB2H") == null) return r[i];
        return null;
    }

    /** The menu takes the phone service that came last, and the factory's comes only when the menu's phone section starts. So ours goes
     *  in when the factory's is there, and again should the factory's ever come anew. Asked every two seconds. */
    synchronized void inFront() throws Exception {
        if (!wanted) return;
        ServiceReference f = factory(context, SI);
        if (f == null || f == factoryAt) return;
        factoryAt = f;
        if (here != null) here.unregister();
        factory = (DSISmartphoneIntegration) context.getService(f);
        Part.log("phones: going in front of the factory's service");
        here = context.registerService(SI, this, ours(SI));
    }

    // what WlRuntime wants
    public int[] resolveIds() { return new int[] { CONNECT, DISCONNECT, LIST, STATE }; }
    public void install(CallFilter service, CallFilter listener) { told = listener; asked = service; }
    public void uninstall(CallFilter service, CallFilter listener) { asked = null; told = null; }

    public void publishDevices(Device[] l) throws Exception {
        list = l;
        for (int i = 0; i < l.length; i++) if (l[i] != null && l[i].deviceID == WlRuntime.DEVICE_ID) wanted = true;
        inFront();
        show(1);
    }

    /** VW hears "started" and then "connected". Here "connected" makes the menu start CarPlay, and only a "started" AFTER that makes the
     *  phone the active one (start()). */
    public void reportState(int id, int s, int method) throws Exception {
        if (s == STARTED) return;
        synchronized (this) { starts = s == CONNECTED; }
        say(s);
    }

    /** The menu has started CarPlay. @return true once for each session */
    boolean start() {
        synchronized (this) {
            if (!starts) return false;
            starts = false;
        }
        say(STARTED);
        return true;
    }

    public String ensureKnown(int id, String name, int type, String address, int method) { return "the menu asks its own question"; }

    private void say(int s) {
        DSISmartphoneIntegrationListener m = menu;
        Part.log(new StringBuffer("phones: state ").append(s).append(m == null ? ", nobody listens" : "").toString());
        if (m != null) m.updateDeviceConnectionState(WlRuntime.DEVICE_ID, s, WlRuntime.METHOD_CARPLAY_VERIFIED, 1);
    }

    private void show(int v) {
        DSISmartphoneIntegrationListener m = menu;
        Device[] l = list;
        Part.log(new StringBuffer("phones: list of ").append(l.length).append(m == null ? ", nobody listens" : "").toString());
        if (m != null) m.updateDiscoveredDevices(l, v);
    }

    private static boolean passes(CallFilter f, String name, int method, Object[] args) {
        return f == null || f.before(name, 0, method, args);
    }

    private DSIListener take(DSIListener l) {
        if (!(l instanceof DSISmartphoneIntegrationListener) || l == this) return l;
        menu = (DSISmartphoneIntegrationListener) l;
        return this;
    }

    private DSIListener mine(DSIListener l) { return l == menu ? this : l; }

    // what the menu asks
    public void setNotification(int[] a, DSIListener l) {
        DSIListener us = take(l);
        if (factory != null) factory.setNotification(a, us);
        show(valid);
    }
    public void setNotification(int a, DSIListener l) {
        DSIListener us = take(l);
        if (factory != null) factory.setNotification(a, us);
        show(valid);
    }
    public void setNotification(DSIListener l) {
        DSIListener us = take(l);
        if (factory != null) factory.setNotification(us);
        show(valid);
    }
    public void clearNotification(int[] a, DSIListener l) { if (factory != null) factory.clearNotification(a, mine(l)); }
    public void clearNotification(int a, DSIListener l) { if (factory != null) factory.clearNotification(a, mine(l)); }
    public void clearNotification(DSIListener l) { if (factory != null) factory.clearNotification(mine(l)); }
    public void connectDevice(int id, int method) {
        boolean on = passes(asked, SI, CONNECT, new Object[] { new Integer(id), new Integer(method) });
        if (on && id != WlRuntime.DEVICE_ID && factory != null) factory.connectDevice(id, method);
    }
    public void disconnectDevice(int id) {
        boolean on = passes(asked, SI, DISCONNECT, new Object[] { new Integer(id) });
        if (on && id != WlRuntime.DEVICE_ID && factory != null) factory.disconnectDevice(id);
    }
    public void requestFactorySettings(int mode) { if (factory != null) factory.requestFactorySettings(mode); }
    public void requestAppConnectContextActive(boolean on) { if (factory != null) factory.requestAppConnectContextActive(on); }

    // what the factory's service tells
    public void updateDiscoveredDevices(Device[] l, int v) {
        Object[] args = { l == null ? new Device[0] : l, new Integer(v) };
        passes(told, SIL, LIST, args);              // WlRuntime puts our phone in
        list = (Device[]) args[0];
        valid = v;
        show(v);
    }
    public void updateDeviceConnectionState(int id, int s, int method, int v) {
        passes(told, SIL, STATE, new Object[] { new Integer(id), new Integer(s), new Integer(method), new Integer(v) });
        if (menu != null) menu.updateDeviceConnectionState(id, s, method, v);
    }
    public void responseFactorySettings(int mode, boolean ok) { if (menu != null) menu.responseFactorySettings(mode, ok); }
    public void updateSWaPStatus(int s, int v) { if (menu != null) menu.updateSWaPStatus(s, v); }
    public void updateUSBResetActive(boolean on, int v) { if (menu != null) menu.updateUSBResetActive(on, v); }
    public void updateAppConnectContextRequested(boolean on, int v) { if (menu != null) menu.updateAppConnectContextRequested(on, v); }
    public void asyncException(int code, String text, int request) { if (menu != null) menu.asyncException(code, text, request); }
}
