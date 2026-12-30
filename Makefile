include $(TOPDIR)/rules.mk

LUCI_TITLE:=LuCI native Xiaoya user management
LUCI_DEPENDS:=+luci-base +docker +flock +jsonfilter
LUCI_PKGARCH:=all
PKG_VERSION:=0.1.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE

include ../../luci.mk
