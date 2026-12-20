// 卡通上色共用的打光：亮面暗面只分兩階，中間不漸層，色塊才乾淨。
// 暗面的顏色不在這裡算，交給環境光；這裡只決定「這一點算不算被燈照到」。

// 法線和燈的夾角過了這條線才算亮面。比 0 大一點，側面貼著光的地方不會閃。
const float LIT_EDGE = 0.08;
// 亮暗交界留這麼寬的過渡，只為了不出鋸齒。
const float LIT_EDGE_SOFTNESS = 0.02;

void light() {
	float lit = smoothstep(
		LIT_EDGE - LIT_EDGE_SOFTNESS, LIT_EDGE + LIT_EDGE_SOFTNESS, dot(NORMAL, LIGHT)
	);
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
}
