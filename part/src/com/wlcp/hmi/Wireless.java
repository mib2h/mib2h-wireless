/* SPDX-License-Identifier: GPL-3.0-or-later */
package com.wlcp.hmi;

import org.osgi.framework.BundleContext;

/** The door between our part of the menu and chrzanowy's CarPlay logic. */
public final class Wireless {
    static MenuSi phones;
    static MenuCp carplay;

    private Wireless() { }

    public static void start(BundleContext c) {
        phones = new MenuSi(c);
        carplay = new MenuCp(c, phones);
        WlRuntime.instance().attach();
    }

    /** Every two seconds. */
    public static void tick() throws Exception {
        phones.inFront();
    }
}
