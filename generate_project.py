from pathlib import Path
import plistlib
root=Path(__file__).parent
def plist(platform):
    d={"CFBundleDevelopmentRegion":"ru","CFBundleExecutable":"$(EXECUTABLE_NAME)","CFBundleIdentifier":"$(PRODUCT_BUNDLE_IDENTIFIER)","CFBundleInfoDictionaryVersion":"6.0","CFBundleName":"$(PRODUCT_NAME)","CFBundlePackageType":"APPL","CFBundleShortVersionString":"1.0","CFBundleVersion":"1","NSLocalNetworkUsageDescription":"Relay connects your iPhone and Mac on your local network.","NSBonjourServices":["_remote-deck._tcp","_remote-deck._udp"]}
    if platform=="iPhone": d.update({"UILaunchScreen":{},"UISupportedInterfaceOrientations":["UIInterfaceOrientationPortrait"],"UIApplicationSupportsIndirectInputEvents":True})
    else: d.update({"NSHighResolutionCapable":True,"LSMinimumSystemVersion":"14.0"})
    (root/platform/"Info.plist").write_bytes(plistlib.dumps(d))
for p in ["iPhone","Mac"]: plist(p)
objects={}
def obj(body):
    k=f"{len(objects)+1:024X}";objects[k]=body;return k
def arr(a):return "(" + ",".join(a) + ")"
def ref(path,typ="sourcecode.swift",tree='"<group>"'):
    return obj(f'isa = PBXFileReference; lastKnownFileType = {typ}; path = "{path}"; sourceTree = {tree};')
def config(name,settings):return obj(f'isa = XCBuildConfiguration; buildSettings = {{ {settings} }}; name = {name};')
def cfglist(settings):
    return obj(f'isa = XCConfigurationList; buildConfigurations = {arr([config("Debug",settings),config("Release",settings)])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
common=ref("Shared/Protocol.swift")
src={p:[ref(f"{p}/{f}") for f in (["Connection.swift","Trackpad.swift","RemoteDeckApp.swift"] if p=="iPhone" else ["Host.swift"])] for p in ["iPhone","Mac"]}
products={p:ref("Relay.app" if p=="iPhone" else "Relay Host.app","wrapper.application","BUILT_PRODUCTS_DIR") for p in src}
product_group=obj(f'isa = PBXGroup; children = {arr(list(products.values()))}; name = Products; sourceTree = "<group>";')
main_group=obj(f'isa = PBXGroup; children = {arr([common,*src["iPhone"],*src["Mac"],product_group])}; sourceTree = "<group>";')
targets=[]
for p in src:
    ios=p=="iPhone"; name="Relay" if ios else "Relay Host"; sdk="iphoneos" if ios else "macosx"; deploy="IPHONEOS_DEPLOYMENT_TARGET = 17.0; TARGETED_DEVICE_FAMILY = 1;" if ios else "MACOSX_DEPLOYMENT_TARGET = 14.0; ENABLE_APP_SANDBOX = NO;"
    files=[obj(f'isa = PBXBuildFile; fileRef = {r};') for r in [common,*src[p]]]
    phase=obj(f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {arr(files)}; runOnlyForDeploymentPostprocessing = 0;')
    res=obj('isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
    settings=f'SDKROOT = {sdk}; PRODUCT_NAME = "{name}"; PRODUCT_BUNDLE_IDENTIFIER = com.example.relay.{"ios" if ios else "host"}; INFOPLIST_FILE = {p}/Info.plist; SWIFT_VERSION = 5.0; CODE_SIGN_STYLE = Automatic; {deploy} GENERATE_INFOPLIST_FILE = NO; CLANG_ENABLE_MODULES = YES; ENABLE_HARDENED_RUNTIME = NO;'
    cl=cfglist(settings)
    targets.append(obj(f'isa = PBXNativeTarget; buildConfigurationList = {cl}; buildPhases = {arr([phase,res])}; buildRules = (); dependencies = (); name = "{name}"; productName = "{name}"; productReference = {products[p]}; productType = "com.apple.product-type.application";'))
projcfg=cfglist('SWIFT_VERSION = 5.0;')
project=obj(f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2730; }}; buildConfigurationList = {projcfg}; compatibilityVersion = "Xcode 14.0"; developmentRegion = ru; hasScannedForEncodings = 0; knownRegions = (ru,en,Base); mainGroup = {main_group}; productRefGroup = {product_group}; projectDirPath = ""; projectRoot = ""; targets = {arr(targets)};')
out='// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+"\n".join(f"{k} = {{ {v} }};" for k,v in objects.items())+f'\n}}; rootObject = {project}; }}\n'
(root/"RemoteDeck.xcodeproj"/"project.pbxproj").write_text(out)
