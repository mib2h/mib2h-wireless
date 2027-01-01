package org.mib2h.part;

import java.lang.reflect.Array;
import java.lang.reflect.Field;
import java.lang.reflect.Modifier;
import java.util.Hashtable;
import org.dsi.ifc.base.DSIListener;
import org.dsi.ifc.carplay.AppState;
import org.dsi.ifc.carplay.AppStateRequest;
import org.dsi.ifc.carplay.DSICarplay;
import org.dsi.ifc.carplay.DSICarplayListener;
import org.dsi.ifc.carplay.Resource;
import org.dsi.ifc.carplay.ResourceRequest;
import org.dsi.ifc.carplay.ServiceConfiguration;
import org.dsi.ifc.carplay.TouchEvent;
import org.osgi.framework.BundleContext;
import org.osgi.framework.ServiceRegistration;

/** Step 3: a CarPlay service that plays nothing. It writes down what the menu asks for, so we know what each brand wants.
 *  The values are read by name: the oldest menus lack two of them. */
final class Look implements DSICarplay {
    private static final int SOUND = 1, SCREEN = 2, CAR_HAS_IT = 1, PHONE_HAS_IT = 2, MUSIC = 2;
    private ServiceRegistration here;
    private volatile DSICarplayListener menu;
    private volatile int step = -1;

    void come(BundleContext c) {
        if (here != null) return;
        Hashtable p = new Hashtable();
        p.put("DEVICE_NAME", Part.CARPLAY);
        p.put("DEVICE_INSTANCE", new Integer(0));
        p.put("MIB2H", "1");
        here = c.registerService(Part.CARPLAY, this, p);
        Part.log("carplay: our service is there");
    }

    void go() {
        if (here == null) return;
        here.unregister();
        here = null;
        Part.log("carplay: our service is gone");
    }

    private static void said(String what, Object value) {
        StringBuffer b = new StringBuffer("carplay: ").append(what).append(' ');
        try {
            show(b, value, 0);
        } catch (Throwable e) {
            b.append(e);
        }
        Part.log(b.toString());
    }

    private static void show(StringBuffer b, Object o, int depth) throws Exception {
        if (o == null || o instanceof String || o instanceof Number || o instanceof Boolean) {
            b.append(o);
        } else if (o.getClass().isArray()) {
            b.append('[');
            for (int i = 0; i < Array.getLength(o) && i < 12; i++) {
                if (i > 0) b.append(", ");
                show(b, Array.get(o, i), depth + 1);
            }
            b.append(']');
        } else if (depth < 3) {
            Field[] f = o.getClass().getFields();
            b.append('{');
            for (int i = 0; i < f.length; i++) {
                if (Modifier.isStatic(f[i].getModifiers())) continue;
                b.append(f[i].getName()).append('=');
                if (f[i].getName().startsWith("bluetooth")) b.append("(not written down)");
                else show(b, f[i].get(o), depth + 1);
                b.append(' ');
            }
            b.append('}');
        }
    }

    private static Object two(int a, int b) { return new int[] { a, b }; }

    /** Every two seconds. In the order of a real session: first the car has screen and sound, then the phone. The menu opens
     *  its CarPlay screen on the change from car to phone, so "the phone has it" alone shows nothing.
     *  @return true once, when the menu has started CarPlay: the phone list must now say "started" */
    boolean tick() {
        DSICarplayListener m = menu;
        if (m == null || step < 0) return false;
        step++;
        if (step == 1) return true;
        if (step == 2) owners(m, CAR_HAS_IT, CAR_HAS_IT);
        else if (step == 3) owners(m, PHONE_HAS_IT, CAR_HAS_IT);
        else if (step == 5) { owners(m, PHONE_HAS_IT, PHONE_HAS_IT); m.updateMainAudioType(MUSIC, 1); step = -1; }
        return false;
    }

    private static void owners(DSICarplayListener m, int screen, int sound) {
        Part.log((screen == PHONE_HAS_IT ? "carplay: screen phone, sound " : "carplay: screen car, sound ").concat(
            sound == PHONE_HAS_IT ? "phone" : "car"));
        m.updateMode(new Resource[] { new Resource(SCREEN, screen), new Resource(SOUND, sound) },
            new AppState[] { new AppState(1, 0, 0), new AppState(2, 0, 0), new AppState(3, 0, 1) }, 1);
    }

    private void listens(Object what, DSIListener l) {
        said("the menu listens", what);
        if (l instanceof DSICarplayListener) menu = (DSICarplayListener) l;
    }

    public void startService(ServiceConfiguration c) { said("start", c); step = 0; }
    public void postButtonEvent(int button, int state) { said("button, state", two(button, state)); }
    public void postTouchEvent(int a, int b, TouchEvent[] t) { said("touch", t); }
    public void postRotaryEvent(int n) { said("knob", new Integer(n)); }
    public void postCharacterEvent(int n, String[] s) { said("characters", new Integer(n)); }
    public void requestModeChange(ResourceRequest[] r, AppStateRequest[] a, String why) {
        said("mode change, resources", r);
        said("mode change, apps", a);
        said("mode change, reason", why);
    }
    public void responseUpdateMode(Resource[] r, AppState[] a) { said("mode taken", r); }
    public void responseBTDeactivation() { said("bluetooth is off", null); }
    public void requestUI(int n) { said("show", new Integer(n)); }
    public void requestUI2(String url) { said("show page", url); }
    public void requestNightMode(boolean on) { said("night", on ? "on" : "off"); }
    public void requestSIRIAction(int n) { said("siri", new Integer(n)); }
    public void responseUpdateMainAudioType(int n) { said("sound granted", new Integer(n)); }
    public void setNotification(int[] a, DSIListener l) { listens(a, l); }
    public void setNotification(int a, DSIListener l) { listens(new Integer(a), l); }
    public void setNotification(DSIListener l) { listens("all", l); }
    public void clearNotification(int[] a, DSIListener l) { }
    public void clearNotification(int a, DSIListener l) { }
    public void clearNotification(DSIListener l) { }
}
