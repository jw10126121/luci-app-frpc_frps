include $(TOPDIR)/rules.mk

PKG_NAME:=frp
PKG_VERSION:=0.72.1
PKG_RELEASE:=2

FRP_SHA256_amd64:=2cd1ea94ad059d457d52a74a5346fa7807ed196187405e834f5547df20ee4394
FRP_SHA256_arm64:=3e871c34999cc25a20078fe3ccd3e58c6bdd339abe7a07320c5431cb08f0ce2d

ifneq ($(FRP_SDK_GOARCH),)
PKG_SOURCE:=frp_$(PKG_VERSION)_linux_$(FRP_SDK_GOARCH).tar.gz
PKG_SOURCE_URL:=https://github.com/fatedier/frp/releases/download/v$(PKG_VERSION)/
PKG_HASH:=$(FRP_SHA256_$(FRP_SDK_GOARCH))
ifeq ($(PKG_HASH),)
  $(error Unsupported FRP SDK architecture: $(FRP_SDK_GOARCH))
endif
else

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/fatedier/frp/tar.gz/v$(PKG_VERSION)?
PKG_HASH:=9fcf620b4c56e2e6d5249ac771aa663cd41008c0de0dc63dbc24a3f891a48de1
endif

PKG_MAINTAINER:=Richard Yu <yurichard3839@gmail.com>
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

# Firmware integrations still build from source with the target toolchain.
ifeq ($(FRP_SDK_GOARCH),)
PKG_BUILD_DEPENDS:=golang/host node/host
PKG_BUILD_PARALLEL:=1
PKG_BUILD_FLAGS:=no-mips16
PKG_USE_MIPS16:=0

GO_PKG:=github.com/fatedier/frp
GO_PKG_BUILD_PKG:=github.com/fatedier/frp/cmd/...
GO_PKG_LDFLAGS:=-s -w
GO_PKG_LDFLAGS_X:=github.com/fatedier/frp/pkg/util/version.version=$(PKG_VERSION)

endif

include $(INCLUDE_DIR)/package.mk
ifneq ($(FRP_SDK_GOARCH),)
  FRP_BIN_DIR:=$(PKG_BUILD_DIR)
  FRP_CONF_DIR:=$(PKG_BUILD_DIR)
  define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	tar -xzf $(DL_DIR)/$(PKG_SOURCE) --strip-components=1 -C $(PKG_BUILD_DIR)
  endef
  define Build/Compile
	true
  endef
else
  include $(TOPDIR)/feeds/packages/lang/golang/golang-package.mk
  FRP_BIN_DIR=$(GO_PKG_BUILD_BIN_DIR)
  FRP_CONF_DIR:=$(PKG_BUILD_DIR)/conf
  define Build/Compile
	cd "$(PKG_BUILD_DIR)/web" && npm ci --include=dev --no-audit --no-fund
	cd "$(PKG_BUILD_DIR)/web" && npm run build --workspace frpc
	cd "$(PKG_BUILD_DIR)/web" && npm run build --workspace frps
	$(call GoPackage/Build/Compile)
  endef
endif

define Package/frp/install
	$(INSTALL_DIR) $(1)/usr/bin/
	$(INSTALL_BIN) $(FRP_BIN_DIR)/$(2) $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/etc/frp/$(2).d/
	$(INSTALL_DATA) $(FRP_CONF_DIR)/$(2).toml $(1)/etc/frp/$(2).d/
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
