const hre = require("hardhat");
const fs = require("fs");

/**
 * 캠페인 생성 예시 스크립트
 * 실제 운영에서는 백엔드에서 호출됩니다
 */
async function main() {
  console.log("📝 캠페인 생성 예시 스크립트\n");

  // 배포된 Factory 주소 불러오기
  const deploymentFile = `./deployments/${hre.network.name}.json`;
  if (!fs.existsSync(deploymentFile)) {
    throw new Error(`배포 정보 파일을 찾을 수 없습니다: ${deploymentFile}`);
  }

  const deploymentInfo = JSON.parse(fs.readFileSync(deploymentFile, "utf8"));
  const factoryAddress = deploymentInfo.contracts.CampaignFactoryProxy;

  console.log("🏭 Factory 프록시 주소:", factoryAddress);
  console.log("");

  // Factory 컨트랙트 연결
  const CampaignFactory = await ethers.getContractFactory("CampaignFactory");
  const factory = CampaignFactory.attach(factoryAddress);

  // 캠페인 생성 파라미터
  const campaignId = 1; // 백엔드 DB의 캠페인 ID
  const beneficiary = "0x70997970C51812dc3A010C7d01b50e0d17dc79C8"; // 수혜자 주소 (예시)
  const goal = ethers.parseEther("10"); // 목표: 10 ETH
  const deadline = Math.floor(Date.now() / 1000) + 30 * 24 * 60 * 60; // 30일 후
  const acceptedToken = ethers.ZeroAddress; // ETH 사용

  console.log("📋 캠페인 정보:");
  console.log("   - 캠페인 ID:", campaignId);
  console.log("   - 수혜자:", beneficiary);
  console.log("   - 목표 금액:", ethers.formatEther(goal), "ETH");
  console.log("   - 마감 시간:", new Date(deadline * 1000).toLocaleString());
  console.log("   - 허용 토큰:", acceptedToken === ethers.ZeroAddress ? "ETH" : acceptedToken);
  console.log("");

  // 캠페인 생성
  console.log("🚀 캠페인 생성 중...");
  const tx = await factory.createCampaign(
    campaignId,
    beneficiary,
    goal,
    deadline,
    acceptedToken
  );

  console.log("⏳ 트랜잭션 대기 중...");
  const receipt = await tx.wait();

  // 이벤트에서 캠페인 주소 추출
  const event = receipt.logs.find(
    (log) => log.fragment && log.fragment.name === "CampaignCreated"
  );

  if (event) {
    const campaignAddress = event.args.campaignAddress;
    console.log("");
    console.log("✅ 캠페인 생성 완료!");
    console.log("   캠페인 주소:", campaignAddress);
    console.log("   트랜잭션:", receipt.hash);
    console.log("");

    // 캠페인 상세 정보 조회
    const Campaign = await ethers.getContractFactory("Campaign");
    const campaign = Campaign.attach(campaignAddress);

    console.log("📊 캠페인 상세 정보:");
    console.log("   - 수혜자:", await campaign.beneficiary());
    console.log("   - 목표:", ethers.formatEther(await campaign.goal()), "ETH");
    console.log("   - 현재 모금액:", ethers.formatEther(await campaign.raised()), "ETH");
    console.log("   - 목표 달성:", await campaign.isGoalReached() ? "달성" : "미달성");
    console.log("");
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("❌ 실행 실패:", error);
    process.exit(1);
  });

