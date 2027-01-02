/* SPDX-License-Identifier: GPL-3.0-or-later */
package com.wlcp.hmi;

import java.util.Hashtable;
import org.dsi.ifc.base.DSIListener;
import org.dsi.ifc.carplay.AppState;
import org.dsi.ifc.carplay.DSICarplay;
import org.dsi.ifc.carplay.DSICarplayListener;
import org.dsi.ifc.carplay.Resource;
import org.mib2h.part.Part;
import org.osgi.framework.BundleContext;
import org.osgi.framework.ServiceReference;
import org.osgi.framework.ServiceRegistration;

/** chrzanowy's CpPort for the Audi and Porsche menu: only the unit's public interface (OSGi and DSI), no class of the menu itself. */
final class MenuCp implements CpPort {
    static final String CP = "org.dsi.ifc.carplay.DSICarplay";
    static final int CAR = 1, PHONE = 2, SCREEN = 2;
    private final BundleContext context;
    private final MenuSi phones;

    MenuCp(BundleContext c, MenuSi p) {
        context = c;
        phones = p;
    }

    public Object register(DSICarplay standIn) throws Exception {
        return context.registerService(CP, standIn, MenuSi.ours(CP));
    }

    public void unregister(Object handle, boolean hideFromSkeleton) throws Exception {
        ((ServiceRegistration) handle).unregister();
    }

    /** The factory's own service, there while an iPhone is on the cable: then ours keeps away. */
    public boolean nativePresent(Object own) throws Exception {
        return MenuSi.factory(context, CP) != null;
    }

    /** Only VW's menu needs telling twice. */
    public void reannounceNative(Object own) throws Exception { }

    private static DSICarplayListener to(DSIListener l) {
        if (!(l instanceof DSICarplayListener)) throw new IllegalStateException("the menu does not listen yet");
        return (DSICarplayListener) l;
    }

    /** The menu opens its CarPlay screen when the phone is the active one AND the screen changes from car to phone. So at the first
     *  news of a session: "started", "the car has it", and only then what is. */
    public void updateMode(DSIListener given, Resource[] resources, AppState[] appStates) throws Exception {
        DSICarplayListener m = to(given);
        if (phones.start()) {
            Part.log("carplay: first the car has the screen, then the phone");
            m.updateMode(CpRuntime.resources(CAR, CAR), appStates, 1);
        }
        m.updateMode(resources, appStates, 1);
    }

    public void oemAppSelected(DSIListener given) throws Exception { to(given).oemAppSelected(); }
    public void updateMainAudioType(DSIListener given, int type) throws Exception { to(given).updateMainAudioType(type, 1); }
    public void duckAudio(DSIListener given, int ms, double volume) throws Exception { to(given).duckAudio(ms, volume); }
    public void unduckAudio(DSIListener given, int ms) throws Exception { to(given).unduckAudio(ms); }

    /** Nobody waits for this answer here: in the emulated A3 and A6/A7 the menu goes on without it. */
    public void responseModeChange(Resource[] resources, AppState[] appStates) throws Exception { }

    /** "On": the hotspot is our own card's work, CarPlay's menu part never switches it. */
    public int[] hotspot() throws Exception { return new int[] { 1, 1, 0 }; }
    public void toggleHotspot() throws Exception { throw new IllegalStateException("not ours to switch"); }

    /** Unknown: then the menu's own word for it counts (requestNightMode, startInNightMode). */
    public int dayNight() throws Exception { return DAYNIGHT_NO_FIELDS; }
}
