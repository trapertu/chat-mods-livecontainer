// Resource compiler for exteraGram's adaptive Android launcher assets.
// Usage: node scripts/build-icons.cjs /path/to/exteraGram  (sharp 0.34.5)
// Inputs are the upstream appicons directory, colours and Russian titles.
// Artists are credited in ExteraIcons.json and in the in-app picker.
const fs = require("node:fs");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const sharp = require("sharp");
const revision = "b4d852f48f2734a0bee1a74a0939be621612262a";
const root = path.join(__dirname, "..", "branding");
const repo = process.argv[2];
const read = file => execFileSync("git", ["-C", repo, "show", revision + ":TMessagesProj/" + file], { maxBuffer: 8 << 20 });
const icons = JSON.parse(read("appicons/icons.json")).icons;
const strings = read("src/main/res/values-ru/extera.xml").toString();
const colors = read("src/main/res/values/colors.xml").toString();
const info = { author: "xcode", version: 1 };
function json(file, data) {
    fs.mkdirSync(path.dirname(file), {recursive: true});
    fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
}
function layer(icon, kind) {
    if (icon.id === "winter" && kind === "foreground") return layer(icons[0], kind);
    if (icon.id === "monet") {
        // iOS has no Android wallpaper palette. Use a fixed pair for Monet.
        const xml = read("src/main/res/drawable-v31/ic_foreground_monet.xml").toString();
        const curve = xml.match(/android:pathData="([^"]+)"/)[1];
        return Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="108" height="108"><path fill="#28477a" d="' + curve + '"/></svg>');
    }
    const author = icon.author === "exteraGram" ? "exteragram" : icon.author;
    const ext = icon.id === "google26" ? "svg" : icon.id === "osu" ? "png" : "webp";
    return read("appicons/" + author + "/" + icon.id + "/ic_launcher_" + kind + "." + ext);
}
async function render(icon) {
    // Match AppIconPreviewLoader's size/4 inset beyond all four edges.
    const size = icon.id === "default" ? 1024 : 256;
    const side = size * 1.5;
    const layers = [];
    let background = "#ffffff";
    if (!icon.background) layers.push(layer(icon, "background"));
    else if (icon.id === "monet") background = "#d7e5ff";
    else if (icon.background !== "@color/white") {
        const key = icon.background.split("/")[1];
        background = colors.match(new RegExp('<color name="' + key + '">(#[a-fA-F0-9]+)</color>'))[1];
    }
    layers.push(layer(icon, "foreground"));
    const composite = await Promise.all(layers.map(async bytes => ({
        input: await sharp(bytes, {density: 384}).resize(side, side).png().toBuffer()
    })));
    const full = await sharp({create:{width:side,height:side,channels:3,background}}).composite(composite).png().toBuffer();
    return sharp(full).extract({left:size/4,top:size/4,width:size,height:size}).removeAlpha().png().toBuffer();
}
async function output(data, file, pixels) {
    fs.mkdirSync(path.dirname(file), {recursive:true});
    await sharp(data).resize(pixels, pixels).png({compressionLevel:9}).toFile(file);
}
async function primary(data) {
    const catalog = path.join(root,"Extera.xcassets");
    json(path.join(catalog,"Contents.json"),{info});
    const dir = path.join(catalog,"ExteraApp.appiconset");
    const images = [];
    // The 76-point 1x launcher icon is only valid for targets before iOS 10.
    fs.rmSync(path.join(dir, "ipad-76-1.png"), {force:true});
    for (const [idiom,sizes,scales] of [
        ["iphone",[20,29,40,60],[2,3]],
        ["ipad",[20,29,40],[1,2]],
        ["ipad",[76,83.5],[2]],
        ["ios-marketing",[1024],[1]]
    ]) {
        for (const size of sizes) for (const scale of scales) {
            const filename = [idiom, size, scale].join("-") + ".png";
            images.push({idiom,filename,size:size+"x"+size,scale:scale+"x"});
            await output(data,path.join(dir,filename),size*scale);
        }
    }
    json(path.join(dir,"Contents.json"),{images,info});
    await output(data,path.join(root,"ExteraPreview.png"),256);
}
async function build() {
    const index = [];
    for (const icon of icons.filter(x=>!x.assetsOnly)) {
        const data = await render(icon);
        const title = icon.id === "default" ? "Основная" : icon.title || strings.match(new RegExp('<string name="' + icon.titleRes + '"[^>]*>([^<]*)</string>'))[1];
        const name = icon.id === "default" ? "ExteraPreview" : "Extera" + icon.id.split("_").map(s=>s[0].toUpperCase()+s.slice(1)).join("");
        index.push({name,title,author:icon.author});
        if (icon.id === "default") await primary(data);
        else {
            const dir = path.join(root,name+".alticon");
            for (const [suffix, pixels] of [["@2x",120],["@3x",180],["Ipad",76],["Ipad@2x",152],["LargeIpad@2x",167]]) {
                await output(data,path.join(dir,name+suffix+".png"),pixels);
            }
        }
    }
    json(path.join(root,"ExteraIcons.json"),index);
    console.log("Compiled",index.length,"launcher icons");
}
build().catch(error=>{console.error(error);process.exitCode=1});
