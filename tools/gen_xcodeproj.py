#!/usr/bin/env python3
"""Generates Rem0use.xcodeproj (no XcodeGen/Tuist needed). Run from the repo root."""
import hashlib, os, glob

def uid(s): return hashlib.md5(s.encode()).hexdigest()[:24].upper()

targets = [
  dict(name="Rem0use", dir="RemouseClient", sdk="iphoneos", product="Rem0use.app", bundle="com.example.rem0use",
       extra={"IPHONEOS_DEPLOYMENT_TARGET":"18.0","INFOPLIST_FILE":"RemouseClient/Info.plist","TARGETED_DEVICE_FAMILY":'"1"',
                            "INFOPLIST_KEY_NSBluetoothAlwaysUsageDescription":'"Rem0use se connecte à ton Mac en Bluetooth."',
              "INFOPLIST_KEY_NSMotionUsageDescription":'"Le gyroscope sert à déplacer le curseur (air mouse)."',
              "INFOPLIST_KEY_UILaunchScreen_Generation":"YES",
              "INFOPLIST_KEY_UISupportedInterfaceOrientations":'"UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"',
              "INFOPLIST_KEY_UIApplicationSceneManifest_Generation":"YES",
              "INFOPLIST_KEY_CFBundleDisplayName":"Rem0use","ASSETCATALOG_COMPILER_APPICON_NAME":"AppIcon","CODE_SIGN_ENTITLEMENTS":"RemouseClient/Rem0use.entitlements"}),
  dict(name="Rem0useServer", dir="RemouseServer", sdk="macosx", product="Rem0useServer.app", bundle="com.example.rem0use.server",
       extra={"MACOSX_DEPLOYMENT_TARGET":"15.0","INFOPLIST_FILE":"RemouseServer/Info.plist","INFOPLIST_KEY_LSUIElement":"YES",
              "INFOPLIST_KEY_LSApplicationCategoryType":'"public.app-category.utilities"',
              "INFOPLIST_KEY_NSBluetoothAlwaysUsageDescription":'"Rem0use accepte la connexion de ton iPhone en Bluetooth."',
              "ASSETCATALOG_COMPILER_APPICON_NAME":"AppIcon","ENABLE_APP_SANDBOX":"NO","ENABLE_HARDENED_RUNTIME":"NO","CODE_SIGN_ENTITLEMENTS":"RemouseServer/Rem0useServer.entitlements"}),
]
shared = sorted(glob.glob("Shared/*.swift"))
objs = []   # (id, body)
def add(i, body): objs.append((i, body))

main_group_children=[]; target_ids=[]; proj_cfgs=[]
root_files=[]
groups=[]
for t in targets:
    srcs = sorted(glob.glob(t["dir"]+"/*.swift"))
    t["files"] = srcs + shared
for t in targets:
    t["refs"]={}; t["build"]=[]
    for f in t["files"]:
        r=uid("ref"+f)
        if r not in [o[0] for o in objs]:
            add(r, f'{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {os.path.basename(f)}; sourceTree = "<group>"; }}')
        b=uid(t["name"]+"build"+f)
        add(b, f'{{isa = PBXBuildFile; fileRef = {r}; }}')
        t["build"].append(b)

def group(name, files, extra=[]):
    gid=uid("group"+name)
    kids=" ".join(uid("ref"+f)+"," for f in files)+" ".join(extra)
    add(gid, f'{{isa = PBXGroup; children = ({kids}); path = {name}; sourceTree = "<group>"; }}')
    return gid
def resource(tag, name, ftype):
    r=uid("ref-"+name+tag); b=uid("build-"+name+tag)
    add(r,f'{{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {name}; sourceTree = "<group>"; }}')
    add(b,f'{{isa = PBXBuildFile; fileRef = {r}; }}')
    return r,b
res={}
for tag in ("client","server"):
    items=[resource(tag,"Assets.xcassets","folder.assetcatalog"),
           resource(tag,"Localizable.xcstrings","text.json.xcstrings"),
           resource(tag,"InfoPlist.xcstrings","text.json.xcstrings")]
    res[tag]=items
g_client=group("RemouseClient", sorted(glob.glob("RemouseClient/*.swift")), [r+"," for r,b in res["client"]])
g_server=group("RemouseServer", sorted(glob.glob("RemouseServer/*.swift")), [r+"," for r,b in res["server"]])
g_shared=group("Shared", shared)
prod_ids=[]
for t in targets:
    p=uid("prod"+t["name"]); t["prod"]=p; prod_ids.append(p)
    add(p, f'{{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {t["product"]}; sourceTree = BUILT_PRODUCTS_DIR; }}')
g_prod=uid("group-products")
add(g_prod, f'{{isa = PBXGroup; children = ({" ".join(p+"," for p in prod_ids)}); name = Products; sourceTree = "<group>"; }}')
g_main=uid("group-main")
add(g_main, f'{{isa = PBXGroup; children = ({g_client}, {g_server}, {g_shared}, {g_prod},); sourceTree = "<group>"; }}')

def cfg(name, settings):
    s="".join(f"\t\t\t\t{k} = {v};\n" for k,v in settings.items())
    return f'{{isa = XCBuildConfiguration; buildSettings = {{\n{s}\t\t\t}}; name = {name}; }}'

base={"SWIFT_VERSION":"5.0","CLANG_ENABLE_MODULES":"YES","ALWAYS_SEARCH_USER_PATHS":"NO","SDKROOT":"auto"}
pc=[]
for n in ["Debug","Release"]:
    i=uid("projcfg"+n); pc.append(i)
    s=dict(base); s["SWIFT_OPTIMIZATION_LEVEL"]='"-Onone"' if n=="Debug" else '"-O"'
    s["ONLY_ACTIVE_ARCH"]="YES" if n=="Debug" else "NO"
    add(i,cfg(n,s))
proj_cl=uid("projcfglist")
add(proj_cl,f'{{isa = XCConfigurationList; buildConfigurations = ({pc[0]}, {pc[1]},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}')

for t in targets:
    cs=[]
    for n in ["Debug","Release"]:
        i=uid("cfg"+t["name"]+n); cs.append(i)
        s={"PRODUCT_NAME":'"$(TARGET_NAME)"',"PRODUCT_BUNDLE_IDENTIFIER":t["bundle"],"GENERATE_INFOPLIST_FILE":"YES",
           "CODE_SIGN_STYLE":"Automatic","SWIFT_VERSION":"5.0","MARKETING_VERSION":"1.0","CURRENT_PROJECT_VERSION":"1",
           "SUPPORTED_PLATFORMS":'"iphoneos iphonesimulator"' if t["sdk"]=="iphoneos" else "macosx",
           "SDKROOT":t["sdk"],"ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS":"NO"}
        s.update(t["extra"]); add(i,cfg(n,s))
    cl=uid("cfglist"+t["name"])
    add(cl,f'{{isa = XCConfigurationList; buildConfigurations = ({cs[0]}, {cs[1]},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}')
    sp=uid("srcphase"+t["name"])
    add(sp,f'{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({" ".join(b+"," for b in t["build"])}); runOnlyForDeploymentPostprocessing = 0; }}')
    fp=uid("fwphase"+t["name"])
    add(fp,'{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }')
    phases=f"{sp}, {fp},"
    rp=uid("respahse"+t["name"])
    ab = " ".join(b+"," for r,b in res["client" if t["sdk"]=="iphoneos" else "server"])
    add(rp,f'{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({ab}); runOnlyForDeploymentPostprocessing = 0; }}')
    phases+=f" {rp},"
    tid=uid("target"+t["name"]); target_ids.append(tid)
    add(tid,f'{{isa = PBXNativeTarget; buildConfigurationList = {cl}; buildPhases = ({phases}); buildRules = (); dependencies = (); name = {t["name"]}; productName = {t["name"]}; productReference = {t["prod"]}; productType = "com.apple.product-type.application"; }}')

proj=uid("project")
add(proj,f'{{isa = PBXProject; attributes = {{BuildIndependentTargetsInParallel = 1; LastUpgradeCheck = 2700;}}; buildConfigurationList = {proj_cl}; compatibilityVersion = "Xcode 14.0"; developmentRegion = fr; hasScannedForEncodings = 0; knownRegions = (fr, en, es, Base,); mainGroup = {g_main}; productRefGroup = {g_prod}; projectDirPath = ""; projectRoot = ""; targets = ({" ".join(x+"," for x in target_ids)}); }}')

out="// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 56;\n\tobjects = {\n"
for i,b in objs: out+=f"\t\t{i} = {b};\n"
out+=f"\t}};\n\trootObject = {proj};\n}}\n"
os.makedirs("Rem0use.xcodeproj",exist_ok=True)
open("Rem0use.xcodeproj/project.pbxproj","w").write(out)
print("ok", len(objs), "objects")
