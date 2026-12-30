include $(TOPDIR)/rules.mk

PKG_NAME:=frp
PKG_VERSION:=0.73.0
PKG_RELEASE:=1

FRP_SHA256_amd64:=9fdf16309634dcee8ef9158de71384a923b7d0ddaa9a20bce86bcbab4d79a32e
FRP_SHA256_arm64:=c90ec4f6d315ec016f238b30057bf1040346b3d6105ac1e09e4ac350a9cd2efa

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
PKG_HASH:=3ddbe2aadc56d43004a5ac140829731648e14de2fb7e443a00b3e6b3a69060fd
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
