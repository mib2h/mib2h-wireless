/* SPDX-License-Identifier: GPL-3.0-or-later */
package com.wlcp.hmi;

/** Stands in for VW's DSIProxyInterceptor, so chrzanowy's classes run in a menu that has no such thing (part/change.py). */
interface CallFilter {
    boolean before(String name, int instance, int method, Object[] args);
    void after(String name, int instance, int method, Object[] args);
}
