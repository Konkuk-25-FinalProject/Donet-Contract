const hre = require("hardhat");

/**
 * 기부 예시 스크립트
 * 캠페인에 ETH를 기부합니다
 */
async function main() {
  const campaignAddress = process.argv[2]; // 커맨드 라인에서 캠페인 주소 입력
  const donationAmount = process.argv[3] || "1"; // 기부 금액 (ETH)

  if (!campaignAddress) {
    console.error("❌ 사용법: node donate-example.js <캠페인_주소> [기부_금액]");
    process.exit(1);
  }

  console.log("💝 기부 예시 스크립트\n");

  const [donor] = await ethers.getSigners();
  console.log("👤 기부자:", donor.address);
  console.log("🎯 캠페인:", campaignAddress);
  console.log("💰 기부 금액:", donationAmount, "ETH");
  console.log("");

  // Campaign 컨트랙트 연결
  const Campaign = await ethers.getContractFactory("Campaign");
  const campaign = Campaign.attach(campaignAddress);

  // 기부 전 상태 확인
  console.log("📊 기부 전 상태:");
  const goalBefore = await campaign.goal();
  const raisedBefore = await campaign.raised();
  console.log("   - 목표:", ethers.formatEther(goalBefore), "ETH");
  console.log("   - 현재 모금액:", ethers.formatEther(raisedBefore), "ETH");
  console.log("   - 진행률:", (Number(raisedBefore) * 100 / Number(goalBefore)).toFixed(2), "%");
  console.log("");

  // 기부 실행
  console.log("🚀 기부 중...");
  const tx = await campaign.donateNative({
    value: ethers.parseEther(donationAmount)
  });

  console.log("⏳ 트랜잭션 대기 중...");
  const receipt = await tx.wait();

  console.log("");
  console.log("✅ 기부 완료!");
  console.log("   트랜잭션:", receipt.hash);
  console.log("");

  // 기부 후 상태 확인
  console.log("📊 기부 후 상태:");
  const raisedAfter = await campaign.raised();
  const isGoalReached = await campaign.isGoalReached();
  console.log("   - 현재 모금액:", ethers.formatEther(raisedAfter), "ETH");
  console.log("   - 진행률:", (Number(raisedAfter) * 100 / Number(goalBefore)).toFixed(2), "%");
  console.log("   - 목표 달성:", isGoalReached ? "✅ 달성!" : "❌ 미달성");
  
  if (isGoalReached) {
    console.log("");
    console.log("🎉 축하합니다! 목표 금액을 달성했습니다!");
    console.log("💸 이제 payout()을 호출하여 수혜자에게 송금할 수 있습니다.");
  }
  console.log("");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ 실행 실패:", error);
    process.exit(1);
  });

