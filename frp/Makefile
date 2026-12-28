include $(TOPDIR)/rules.mk

PKG_NAME:=frp
PKG_VERSION:=0.72.1
PKG_RELEASE:=1

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/fatedier/frp/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=9fcf620b4c56e2e6d5249ac771aa663cd41008c0de0dc63dbc24a3f891a48de1

PKG_MAINTAINER:=Richard Yu <yurichard3839@gmail.com>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

# Firmware builds use the feeds. The SDK script supplies Go and Node
# because older release feeds predate the Go version required by frp.
ifeq ($(FRP_SDK_GOARCH),)
PKG_BUILD_DEPENDS:=golang/host node/host
endif
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16
PKG_USE_MIPS16:=0

GO_PKG:=github.com/fatedier/frp
GO_PKG_BUILD_PKG:=github.com/fatedier/frp/cmd/...
GO_PKG_LDFLAGS:=-s -w
GO_PKG_LDFLAGS_X:=github.com/fatedier/frp/pkg/util/version.version=$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk
ifneq ($(FRP_SDK_GOARCH),)
  GO_PKG_BUILD_BIN_DIR:=$(PKG_BUILD_DIR)/bin
  define Build/CompileGo
	cd "$(PKG_BUILD_DIR)" && CGO_ENABLED=0 GOOS=linux GOARCH=$(FRP_SDK_GOARCH) go build -trimpath -buildvcs=false -ldflags="$(GO_PKG_LDFLAGS) -X $(GO_PKG_LDFLAGS_X)" -o ./bin/ ./cmd/frpc ./cmd/frps
  endef
else
  include $(TOPDIR)/feeds/packages/lang/golang/golang-package.mk
  Build/CompileGo=$(call GoPackage/Build/Compile)
endif

define Build/Compile
	cd "$(PKG_BUILD_DIR)/web" && npm ci --include=dev --no-audit --no-fund
	cd "$(PKG_BUILD_DIR)/web" && npm run build --workspace frpc
	cd "$(PKG_BUILD_DIR)/web" && npm run build --workspace frps
	$(call Build/CompileGo)
endef

define Package/frp/install
	$(INSTALL_DIR) $(1)/usr/bin/
	$(INSTALL_BIN) $(GO_PKG_BUILD_BIN_DIR)/$(2) $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/etc/frp/$(2).d/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/conf/$(2).toml $(1)/etc/frp/$(2).d/
endef

define Package/frp/template
  define Package/$(1)
    SECTION:=net
    CATEGORY:=Network
    SUBMENU:=Web Servers/Proxies
    TITLE:=$(1) - fast reverse proxy $(2)
    URL:=https://github.com/fatedier/frp
    DEPENDS:=$(GO_ARCH_DEPENDS)
  endef

  define Package/$(1)/description
    $(1) is a fast reverse proxy $(2) to help you expose a local server behind
    a NAT or firewall to the internet.
  endef

  define Package/$(1)/conffiles
/etc/frp/$(1).d/$(1).toml
  endef

  define Package/$(1)/install
    $(call Package/frp/install,$$(1),$(1))
  endef
endef

$(eval $(call Package/frp/template,frpc,client))
$(eval $(call Package/frp/template,frps,server))
$(eval $(call BuildPackage,frpc))
$(eval $(call BuildPackage,frps))
