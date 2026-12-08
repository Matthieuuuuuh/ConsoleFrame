#!/bin/bash
# Compile PokePad en release, assemble dist/PokePad.app et la signe (ad hoc par défaut).
# (Anciens noms : ConsoleFrame jusqu'à la v0.8, « PokéPad » avec accent en v0.9-0.10 : une ancienne copie installée est remplacée.)
# Option : CODESIGN_IDENTITY="Nom du certificat" ./build.sh  (garde l'autorisation d'accessibilité entre deux builds)
# Option : UNIVERSAL=1 ./build.sh  (app universelle Apple Silicon + Intel, pour la version à télécharger)
set -euo pipefail
cd "$(dirname "$0")"

PRODUCT="PokePad"               # produit SwiftPM
APP_NAME="PokePad"              # nom affiché (Finder, Dock, réglages de macOS)
EXEC_NAME="PokePad"             # nom du programme (pkill -x PokePad)
OLD_APP_NAMES=("ConsoleFrame" "PokéPad" "PokéPad")   # anciens noms (l'accent peut être écrit de deux façons)
BUNDLE_ID="local.pokepad.PokePad"
OLD_BUNDLE_ID="local.consoleframe.ConsoleFrame"   # avant la v0.11 (réglages repris au lancement)
VERSION="0.11.0"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
GIT_COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo inconnu)"
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

ARCH_FLAGS=()
if [ "${UNIVERSAL:-0}" = "1" ]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi

echo "==> Compilation (release${ARCH_FLAGS:+, universelle})"
swift build -c release --product "$PRODUCT" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release --show-bin-path ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"})"

APP="dist/${APP_NAME}.app"
echo "==> Assemblage de ${APP}"
rm -rf "$APP"
for OLD_NAME in "${OLD_APP_NAMES[@]}"; do rm -rf "dist/${OLD_NAME}.app"; done
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$PRODUCT" "$APP/Contents/MacOS/$EXEC_NAME"

# Icône de l'app (dessin original : Resources/AppIcon.svg, déclinée en PNG dans AppIcon.iconset).
if [ -d Resources/AppIcon.iconset ]; then
    iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns" \
        || echo "    (icône non générée : iconutil a échoué)"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>fr</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>PokePadGitCommit</key>
    <string>${GIT_COMMIT}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Skin Delta</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Default</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.rileytestut.delta.skin</string>
            </array>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.rileytestut.delta.skin</string>
            <key>UTTypeDescription</key>
            <string>Skin Delta</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.data</string>
                <string>public.archive</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>deltaskin</string>
                </array>
            </dict>
        </dict>
    </array>
    <key>NSHumanReadableCopyright</key>
    <string>${APP_NAME} — usage personnel</string>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Signature (${SIGN_IDENTITY})"
codesign --force --sign "$SIGN_IDENTITY" --identifier "$BUNDLE_ID" --timestamp=none "$APP"
codesign --verify --verbose=2 "$APP"

# Signature ad hoc : macOS voit chaque build comme une nouvelle app et l'ancienne autorisation
# d'accessibilité reste affichée comme active sans fonctionner. On l'efface pour repartir proprement.
if [ "$SIGN_IDENTITY" = "-" ]; then
    tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
    tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null 2>&1 || true
    RESET_NOTE=1
fi
# Les autorisations de l'ancien identifiant (ConsoleFrame) ne servent plus : on les retire des réglages.
tccutil reset Accessibility "$OLD_BUNDLE_ID" >/dev/null 2>&1 || true
tccutil reset ScreenCapture "$OLD_BUNDLE_ID" >/dev/null 2>&1 || true

# Fait connaître l'app (et le type .deltaskin) au Finder.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
touch "$APP"
[ -x "$LSREGISTER" ] && "$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true

if [ -s "$APP/Contents/Resources/AppIcon.icns" ]; then ICON_NOTE="OK"; else ICON_NOTE="ABSENTE (iconutil a échoué)"; fi

# Une copie déjà installée dans /Applications est remplacée par cette version : sinon Spotlight,
# le Launchpad et « Ouvrir au démarrage » continueraient de lancer l'ancienne (sans icône, par exemple).
INSTALLED="/Applications/${APP_NAME}.app"
# Anciennes copies (« ConsoleFrame », « PokéPad ») : remplacées par « PokePad » (même app, nouveau nom).
for OLD_NAME in "${OLD_APP_NAMES[@]}"; do
    OLD_INSTALLED="/Applications/${OLD_NAME}.app"
    [ "$OLD_INSTALLED" = "$INSTALLED" ] && continue
    if [ -d "$OLD_INSTALLED" ]; then
        [ -x "$LSREGISTER" ] && "$LSREGISTER" -u "$OLD_INSTALLED" >/dev/null 2>&1 || true
        [ ! -d "$INSTALLED" ] && mkdir -p "$INSTALLED"
        rm -rf "$OLD_INSTALLED"
        RENAMED_NOTE="${RENAMED_NOTE:+${RENAMED_NOTE}, }${OLD_NAME}"
    fi
done
if [ -d "$INSTALLED" ]; then
    if rm -rf "$INSTALLED" && ditto "$APP" "$INSTALLED"; then
        touch "$INSTALLED"
        [ -x "$LSREGISTER" ] && "$LSREGISTER" -f "$INSTALLED" >/dev/null 2>&1 || true
        INSTALLED_NOTE="mise à jour (${INSTALLED})"
    else
        INSTALLED_NOTE="ÉCHEC de la mise à jour de ${INSTALLED} : remplace-la à la main"
    fi
fi

echo "==> Terminé : $(pwd)/${APP}"
echo "    Version ${VERSION} (build ${BUILD_NUMBER}, commit ${GIT_COMMIT})"
echo "    Processeurs : $(lipo -archs "$APP/Contents/MacOS/$EXEC_NAME" 2>/dev/null || echo '?')"
echo "    Icône : ${ICON_NOTE}"
[ -n "${INSTALLED_NOTE:-}" ] && echo "    Copie dans Applications : ${INSTALLED_NOTE}"
[ -n "${RENAMED_NOTE:-}" ] && echo "    Ancienne app retirée des Applications : ${RENAMED_NOTE} (remplacée par ${APP_NAME})"
if [ "${RESET_NOTE:-0}" = "1" ]; then
    echo ""
    echo "    Autorisations remises à zéro (build signé ad hoc)."
    echo "    Au lancement, réactive ${APP_NAME} dans Réglages Système › Confidentialité et sécurité › Accessibilité."
fi
